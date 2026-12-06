package supervisor

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"os/exec"
	"strings"
	"sync/atomic"
	"time"

	"github.com/markashook/enterprisesi/runtime-broker/internal/config"
)

type Supervisor struct {
	cfg          config.Config
	active       atomic.Pointer[modelRuntime]
	startupError atomic.Pointer[string]
}

type modelRuntime struct {
	device  string
	image   config.Image
	enabled bool
}

type Status struct {
	MistralRSDevice      string `json:"mistralrs_device,omitempty"`
	ConfigurationApplied bool   `json:"configuration_applied"`
	ConfigurationError   string `json:"configuration_error,omitempty"`
	Network              bool   `json:"network"`
	MistralRS            bool   `json:"mistralrs_running"`
	MistralRSEnabled     bool   `json:"mistralrs_enabled"`
	LiteLLM              bool   `json:"litellm_running"`
	Distro               bool   `json:"distro_running"`
	MistralRSReady       bool   `json:"mistralrs_ready"`
	LiteLLMReady         bool   `json:"litellm_ready"`
	MistralRSDetails     string `json:"mistralrs_details,omitempty"`
	LiteLLMDetails       string `json:"litellm_details,omitempty"`
	Timestamp            string `json:"timestamp"`
}

func New(cfg config.Config) *Supervisor {
	return &Supervisor{cfg: cfg}
}

func (s *Supervisor) Status(ctx context.Context) (Status, error) {
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	status := Status{Timestamp: time.Now().UTC().Format(time.RFC3339)}
	if startupError := s.startupError.Load(); startupError != nil {
		status.ConfigurationError = *startupError
	}
	if active := s.active.Load(); active != nil {
		status.ConfigurationApplied = true
		status.MistralRSDevice = active.device
		status.MistralRSEnabled = active.enabled
	}
	status.Network = s.success(ctx, "network", "inspect", s.cfg.NetworkName)
	if status.MistralRSEnabled {
		status.MistralRS, status.MistralRSDetails = s.containerStatus(ctx, s.cfg.MistralRSContainer)
	} else if status.ConfigurationApplied {
		status.MistralRSDetails = "No approved models configured"
	}
	status.LiteLLM, status.LiteLLMDetails = s.containerStatus(ctx, s.cfg.LiteLLMContainer)
	status.Distro = s.successWsl(ctx)
	status.LiteLLMReady = status.LiteLLM && s.LiteLLMReady(ctx)
	if status.MistralRS && status.LiteLLM {
		probeCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
		defer cancel()
		status.MistralRSReady = s.success(probeCtx, "exec", s.cfg.LiteLLMContainer,
			"python", "-c", "import sys, urllib.request; urllib.request.urlopen(sys.argv[1], timeout=3).close()",
			"http://"+s.cfg.MistralRSContainer+":1234/v1/models")
	}
	return status, nil
}

func (s *Supervisor) Start(ctx context.Context) (_ Status, err error) {
	s.startupError.Store(nil)
	defer func() {
		if err != nil {
			message := err.Error()
			s.startupError.Store(&message)
		}
	}()
	runtime, err := s.configureStartup(ctx)
	if err != nil {
		return Status{}, err
	}
	if err := s.ensureDistro(ctx); err != nil {
		return Status{}, err
	}
	if err := s.ensureImages(ctx, runtime); err != nil {
		return Status{}, err
	}
	if err := s.ensureNetwork(ctx); err != nil {
		return Status{}, err
	}
	if s.containerExists(ctx, "EnterpriseSI-Ollama") {
		if err := s.run(ctx, "remove", "--force", "EnterpriseSI-Ollama"); err != nil {
			return Status{}, err
		}
	}
	// Replace the containers so the startup settings and mounts take effect.
	s.active.Store(nil)
	for _, container := range []string{s.cfg.LiteLLMContainer, s.cfg.MistralRSContainer} {
		if s.containerExists(ctx, container) {
			if err := s.run(ctx, "remove", "--force", container); err != nil {
				return Status{}, err
			}
		}
	}
	if err := s.ensureContainers(ctx, runtime); err != nil {
		return Status{}, err
	}
	s.active.Store(&runtime)
	return s.Status(ctx)
}

func (s *Supervisor) Stop(ctx context.Context) error {
	for _, container := range []string{s.cfg.LiteLLMContainer, s.cfg.MistralRSContainer} {
		running, _ := s.containerStatus(ctx, container)
		if !running {
			continue
		}
		if err := s.run(ctx, "stop", container); err != nil {
			return err
		}
	}
	return nil
}

func (s *Supervisor) Remove(ctx context.Context) error {
	if err := s.Stop(ctx); err != nil {
		return err
	}
	for _, container := range []string{s.cfg.LiteLLMContainer, s.cfg.MistralRSContainer} {
		if s.containerExists(ctx, container) {
			if err := s.run(ctx, "remove", "--force", container); err != nil {
				return err
			}
		}
	}
	if err := s.run(ctx, "network", "remove", s.cfg.NetworkName); err != nil {
		return err
	}
	images := []string{s.cfg.LiteLLMImage}
	for _, image := range s.cfg.MistralRSImages {
		images = append(images, image.Reference)
	}
	for _, image := range images {
		if s.success(ctx, "image", "inspect", image) {
			if err := s.run(ctx, "rmi", "--force", image); err != nil {
				return err
			}
		}
	}
	return nil
}

func (s *Supervisor) RemoveDistro(ctx context.Context) error {
	cmd := exec.CommandContext(ctx, `C:\Windows\System32\wsl.exe`,
		"--terminate", s.cfg.DistroName)
	if err := cmd.Run(); err != nil {
		return err
	}
	cmd = exec.CommandContext(ctx, `C:\Windows\System32\wsl.exe`,
		"--unregister", s.cfg.DistroName)
	if err := cmd.Run(); err != nil {
		return err
	}
	return nil
}

func (s *Supervisor) configureStartup(ctx context.Context) (modelRuntime, error) {
	device, image, err := s.readModelDevice()
	if err != nil {
		return modelRuntime{}, err
	}
	cmd := exec.CommandContext(ctx, `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe`,
		"-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", s.cfg.StartupScriptPath,
		"-ProgramDataRoot", s.cfg.RuntimeRoot, "-MistralRSContainerName", s.cfg.MistralRSContainer,
		"-Device", device, "-OutputDirectory", s.cfg.GeneratedConfigDirectory)
	output, err := cmd.Output()
	if err != nil {
		if exitErr, ok := err.(*exec.ExitError); ok {
			return modelRuntime{}, fmt.Errorf("render startup configuration: %w: %s", err, strings.TrimSpace(string(exitErr.Stderr)))
		}
		return modelRuntime{}, fmt.Errorf("render startup configuration: %w", err)
	}
	switch result := strings.TrimSpace(string(output)); result {
	case "enabled", "disabled":
		return modelRuntime{device: device, image: image, enabled: result == "enabled"}, nil
	default:
		return modelRuntime{}, fmt.Errorf("unexpected startup configuration result %q", result)
	}
}

func (s *Supervisor) readModelDevice() (string, config.Image, error) {
	var settings struct {
		Device string `json:"device"`
	}
	data, err := os.ReadFile(s.cfg.MistralRSDevicePath)
	if err != nil {
		return "", config.Image{}, fmt.Errorf("read startup device configuration: %w", err)
	}
	if err := json.Unmarshal(bytes.TrimPrefix(data, []byte{0xef, 0xbb, 0xbf}), &settings); err != nil {
		return "", config.Image{}, fmt.Errorf("parse startup device configuration: %w", err)
	}
	image, ok := s.cfg.MistralRSImages[settings.Device]
	if !ok {
		return "", config.Image{}, fmt.Errorf("invalid startup device %q; use cpu, cuda-ada, or cuda-blackwell", settings.Device)
	}
	return settings.Device, image, nil
}

func (s *Supervisor) ensureDistro(ctx context.Context) error {
	cmd := exec.CommandContext(ctx, `C:\Windows\System32\wsl.exe`,
		"--distribution", s.cfg.DistroName, "--exec", "/bin/true")
	if cmd.Run() == nil {
		return nil
	}
	distroPath := s.cfg.RuntimeRoot + `\Wsl\` + s.cfg.DistroName
	if err := os.MkdirAll(distroPath, 0755); err != nil {
		return err
	}
	cmd = exec.CommandContext(ctx, `C:\Windows\System32\wsl.exe`,
		"--import", s.cfg.DistroName, distroPath, s.cfg.RootFSPath, "--version", "2")
	return cmd.Run()
}

func (s *Supervisor) ensureImages(ctx context.Context, runtime modelRuntime) error {
	if runtime.enabled {
		if err := s.run(ctx, "image", "load", "--input", runtime.image.Tar); err != nil {
			return err
		}
	}
	return s.run(ctx, "image", "load", "--input", s.cfg.LiteLLMImageTar)
}

func (s *Supervisor) ensureNetwork(ctx context.Context) error {
	if s.success(ctx, "network", "inspect", s.cfg.NetworkName) {
		return nil
	}
	return s.run(ctx, "network", "create", "--internal", s.cfg.NetworkName)
}

func (s *Supervisor) ensureContainers(ctx context.Context, runtime modelRuntime) error {
	for _, container := range []string{s.cfg.MistralRSContainer, s.cfg.LiteLLMContainer} {
		if container == s.cfg.MistralRSContainer && !runtime.enabled {
			continue
		}
		running, _ := s.containerStatus(ctx, container)
		if running {
			continue
		}
		if s.containerExists(ctx, container) {
			if err := s.run(ctx, "start", container); err != nil {
				return err
			}
			continue
		}
		if err := s.run(ctx, s.containerRunArgs(container, runtime)...); err != nil {
			return err
		}
	}
	return nil
}

func (s *Supervisor) containerRunArgs(container string, runtime modelRuntime) []string {
	args := []string{
		"run", "--detach", "--pull", "never", "--name", container,
		"--network", s.cfg.NetworkName, "--restart", "always",
	}
	if container == s.cfg.LiteLLMContainer {
		return append(args,
			"--publish", "127.0.0.1:4000:4000",
			"--volume", s.cfg.LiteLLMConfigPath+":/app/config.yaml:ro",
			"--env", "LITELLM_MASTER_KEY="+s.liteLLMMasterKey(),
			s.cfg.LiteLLMImage, "--config", "/app/config.yaml", "--host", "0.0.0.0", "--port", "4000",
		)
	}
	if runtime.device != "cpu" {
		args = append(args, "--gpus", "all")
	}
	return append(args,
		"--network-alias", s.cfg.MistralRSContainer,
		"--volume", s.cfg.MistralRSModelsPath+":/models:ro",
		"--volume", s.cfg.MistralRSConfigPath+":/mistralrs.toml:ro",
		"--env", "HF_HUB_OFFLINE=1",
		runtime.image.Reference, "from-config", "-f", "/mistralrs.toml",
	)
}

func (s *Supervisor) liteLLMMasterKey() string {
	data, err := os.ReadFile(s.cfg.LiteLLMKeyPath)
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(data))
}

func (s *Supervisor) containerExists(ctx context.Context, name string) bool {
	return s.success(ctx, "inspect", "--type", "container", name)
}

func (s *Supervisor) containerStatus(ctx context.Context, name string) (bool, string) {
	commandArgs := []string{"inspect", "--type", "container", name}
	if s.cfg.WSLCSession != "" {
		commandArgs = append([]string{"--session", s.cfg.WSLCSession}, commandArgs...)
	}
	cmd := exec.CommandContext(ctx, s.cfg.WSLCPath, commandArgs...)
	output, err := cmd.CombinedOutput()
	details := strings.TrimSpace(string(output))
	if err != nil {
		return false, "Container inspect failed"
	}
	lower := strings.ToLower(details)
	running := strings.Contains(lower, `"status": "running"`) ||
		strings.Contains(lower, `"status":"running"`) ||
		strings.Contains(lower, "running")
	if running {
		return true, "Running"
	}
	return false, "Container is not running"
}

func (s *Supervisor) ContainerLogs(ctx context.Context, name string, lines int) (string, error) {
	if lines < 1 {
		lines = 100
	}
	commandArgs := []string{"logs", "--tail", fmt.Sprintf("%d", lines), name}
	if s.cfg.WSLCSession != "" {
		commandArgs = append([]string{"--session", s.cfg.WSLCSession}, commandArgs...)
	}
	cmd := exec.CommandContext(ctx, s.cfg.WSLCPath, commandArgs...)
	output, err := cmd.CombinedOutput()
	details := strings.TrimSpace(string(output))
	if len(details) > 12000 {
		details = details[len(details)-12000:]
	}
	if err != nil {
		return details, fmt.Errorf("wslc logs failed for %s: %w", name, err)
	}
	return details, nil
}

func (s *Supervisor) StreamContainerLogs(ctx context.Context, name string, onLine func(string)) error {
	commandArgs := []string{"logs", "--follow", "--timestamps", "--tail", "100", name}
	if s.cfg.WSLCSession != "" {
		commandArgs = append([]string{"--session", s.cfg.WSLCSession}, commandArgs...)
	}
	cmd := exec.CommandContext(ctx, s.cfg.WSLCPath, commandArgs...)
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return err
	}
	stderr, err := cmd.StderrPipe()
	if err != nil {
		return err
	}
	if err := cmd.Start(); err != nil {
		return err
	}

	readStream := func(reader *bufio.Scanner) {
		scanner := reader
		scanner.Buffer(make([]byte, 4096), 64*1024)
		for scanner.Scan() {
			line := strings.TrimSpace(scanner.Text())
			if line != "" {
				onLine(line)
			}
		}
	}

	done := make(chan struct{}, 2)
	go func() {
		readStream(bufio.NewScanner(stdout))
		done <- struct{}{}
	}()
	go func() {
		readStream(bufio.NewScanner(stderr))
		done <- struct{}{}
	}()
	<-done
	<-done
	return cmd.Wait()
}

func (s *Supervisor) LiteLLMReady(ctx context.Context) bool {
	ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://127.0.0.1:4000/v1/models", nil)
	if err != nil {
		return false
	}
	response, err := http.DefaultClient.Do(request)
	if err != nil {
		return false
	}
	defer response.Body.Close()
	return response.StatusCode == http.StatusUnauthorized ||
		response.StatusCode == http.StatusForbidden
}

func (s *Supervisor) success(ctx context.Context, args ...string) bool {
	err := s.run(ctx, args...)
	return err == nil
}

func (s *Supervisor) successWsl(ctx context.Context) bool {
	cmd := exec.CommandContext(ctx, `C:\Windows\System32\wsl.exe`,
		"--distribution", s.cfg.DistroName, "--exec", "/bin/true")
	return cmd.Run() == nil
}

func (s *Supervisor) run(ctx context.Context, args ...string) error {
	commandArgs := args
	if s.cfg.WSLCSession != "" {
		commandArgs = append([]string{"--session", s.cfg.WSLCSession}, args...)
	}
	cmd := exec.CommandContext(ctx, s.cfg.WSLCPath, commandArgs...)
	var stdout bytes.Buffer
	var stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		details := stderr.String()
		if key := s.liteLLMMasterKey(); key != "" {
			details = strings.ReplaceAll(details, key, "[redacted]")
		}
		return fmt.Errorf("wslc %s failed: %w: %s", args[0], err, details)
	}
	return nil
}
