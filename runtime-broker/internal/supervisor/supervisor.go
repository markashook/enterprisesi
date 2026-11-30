package supervisor

import (
	"bufio"
	"bytes"
	"context"
	"fmt"
	"net/http"
	"os"
	"os/exec"
	"strings"
	"time"

	"github.com/markashook/enterpriseai/runtime-broker/internal/config"
)

type Supervisor struct {
	cfg config.Config
}

type Status struct {
	Network        bool   `json:"network"`
	Ollama         bool   `json:"ollama_running"`
	LiteLLM        bool   `json:"litellm_running"`
	Distro         bool   `json:"distro_running"`
	OllamaReady    bool   `json:"ollama_ready"`
	LiteLLMReady   bool   `json:"litellm_ready"`
	OllamaDetails  string `json:"ollama_details,omitempty"`
	LiteLLMDetails string `json:"litellm_details,omitempty"`
	Timestamp      string `json:"timestamp"`
}

func New(cfg config.Config) *Supervisor {
	return &Supervisor{cfg: cfg}
}

func (s *Supervisor) Run(ctx context.Context) error {
	ticker := time.NewTicker(time.Duration(s.cfg.MonitorIntervalSec) * time.Second)
	defer ticker.Stop()

	if _, err := s.Start(ctx); err != nil {
		return err
	}
	for {
		select {
		case <-ctx.Done():
			return s.Stop(ctx)
		case <-ticker.C:
			if err := s.ensureContainers(ctx); err != nil {
				return err
			}
		}
	}
}

func (s *Supervisor) Status(ctx context.Context) (Status, error) {
	status := Status{Timestamp: time.Now().UTC().Format(time.RFC3339)}
	status.Network = s.success(ctx, "network", "inspect", s.cfg.NetworkName)
	status.Ollama, status.OllamaDetails = s.containerStatus(ctx, s.cfg.OllamaContainer)
	status.LiteLLM, status.LiteLLMDetails = s.containerStatus(ctx, s.cfg.LiteLLMContainer)
	status.Distro = s.successWsl(ctx)
	return status, nil
}

func (s *Supervisor) Start(ctx context.Context) (Status, error) {
	if err := s.ensureDistro(ctx); err != nil {
		return Status{}, err
	}
	if err := s.ensureImages(ctx); err != nil {
		return Status{}, err
	}
	if err := s.ensureNetwork(ctx); err != nil {
		return Status{}, err
	}
	if err := s.ensureContainers(ctx); err != nil {
		return Status{}, err
	}
	status, err := s.Status(ctx)
	if err != nil {
		return status, err
	}
	status.LiteLLMReady = s.waitForHTTP(ctx, "http://127.0.0.1:4000/v1/models", 60*time.Second)
	status.OllamaReady = status.Ollama
	return status, nil
}

func (s *Supervisor) Stop(ctx context.Context) error {
	for _, container := range []string{s.cfg.LiteLLMContainer, s.cfg.OllamaContainer} {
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
	for _, container := range []string{s.cfg.LiteLLMContainer, s.cfg.OllamaContainer} {
		if err := s.run(ctx, "remove", "--force", container); err != nil {
			return err
		}
	}
	if err := s.run(ctx, "network", "remove", s.cfg.NetworkName); err != nil {
		return err
	}
	for _, image := range []string{s.cfg.OllamaImage, s.cfg.LiteLLMImage} {
		if err := s.run(ctx, "rmi", "--force", image); err != nil {
			return err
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

func (s *Supervisor) Restart(ctx context.Context) (Status, error) {
	if err := s.Stop(ctx); err != nil {
		return Status{}, err
	}
	return s.Start(ctx)
}

func RestartContainers(ctx context.Context, cfg config.Config) (Status, error) {
	return New(cfg).Restart(ctx)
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

func (s *Supervisor) ensureImages(ctx context.Context) error {
	if err := s.run(ctx, "image", "load", "--input", s.cfg.OllamaImageTar); err != nil {
		return err
	}
	return s.run(ctx, "image", "load", "--input", s.cfg.LiteLLMImageTar)
}

func (s *Supervisor) ensureNetwork(ctx context.Context) error {
	if s.success(ctx, "network", "inspect", s.cfg.NetworkName) {
		return nil
	}
	return s.run(ctx, "network", "create", "--internal", s.cfg.NetworkName)
}

func (s *Supervisor) ensureContainers(ctx context.Context) error {
	for _, container := range []string{s.cfg.OllamaContainer, s.cfg.LiteLLMContainer} {
		running, details := s.containerStatus(ctx, container)
		if running {
			if err := s.run(ctx, "stop", container); err != nil {
				return err
			}
		}
		if details != "" {
			if err := s.run(ctx, "remove", "--force", container); err != nil {
				return err
			}
		}
		image := s.cfg.OllamaImage
		if container == s.cfg.LiteLLMContainer {
			image = s.cfg.LiteLLMImage
		}
		args := []string{"run", "--detach", "--pull", "never", "--name", container, "--network", s.cfg.NetworkName}
		if container == s.cfg.LiteLLMContainer {
			args = append(args, "--publish", "127.0.0.1:4000:4000")
			args = append(args,
				"--volume", s.cfg.LiteLLMConfigPath+":/app/config.yaml:ro",
				"--env", "LITELLM_MASTER_KEY="+s.liteLLMMasterKey(),
				"--env", "OLLAMA_ENDPOINT=http://"+s.cfg.OllamaContainer+":11434",
			)
		} else {
			args = append(args,
				"--volume", s.cfg.OllamaModelsPath+":/root/.ollama",
				"--env", "OLLAMA_HOST=0.0.0.0:11434",
				"--env", "OLLAMA_MODELS=/root/.ollama",
			)
		}
		args = append(args, "--restart", "always")
		args = append(args, image)
		if container == s.cfg.LiteLLMContainer {
			args = append(args,
				"--config", "/app/config.yaml",
				"--host", "0.0.0.0",
				"--port", "4000",
			)
		}
		if err := s.run(ctx, args...); err != nil {
			return err
		}
	}
	return nil
}

func (s *Supervisor) liteLLMMasterKey() string {
	data, err := os.ReadFile(s.cfg.LiteLLMKeyPath)
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(data))
}

func (s *Supervisor) containerStatus(ctx context.Context, name string) (bool, string) {
	commandArgs := []string{"inspect", name}
	if s.cfg.WSLCSession != "" {
		commandArgs = append([]string{"--session", s.cfg.WSLCSession}, commandArgs...)
	}
	cmd := exec.CommandContext(ctx, s.cfg.WSLCPath, commandArgs...)
	output, err := cmd.CombinedOutput()
	details := strings.TrimSpace(string(output))
	if err != nil {
		return false, details
	}
	lower := strings.ToLower(details)
	running := strings.Contains(lower, `"status": "running"`) ||
		strings.Contains(lower, `"status":"running"`) ||
		strings.Contains(lower, "running")
	return running, details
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

func (s *Supervisor) waitForHTTP(ctx context.Context, url string, timeout time.Duration) bool {
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		request, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
		if err != nil {
			return false
		}
		response, err := http.DefaultClient.Do(request)
		if err == nil {
			response.Body.Close()
			if response.StatusCode < 500 {
				return true
			}
		}
		select {
		case <-ctx.Done():
			return false
		case <-time.After(time.Second):
		}
	}
	return false
}

func (s *Supervisor) LiteLLMReady(ctx context.Context) bool {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://127.0.0.1:4000/v1/models", nil)
	if err != nil {
		return false
	}
	response, err := http.DefaultClient.Do(request)
	if err != nil {
		return false
	}
	defer response.Body.Close()
	return response.StatusCode == http.StatusOK ||
		response.StatusCode == http.StatusUnauthorized ||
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
		return fmt.Errorf("wslc %v failed: %w: %s", commandArgs, err, stderr.String())
	}
	return nil
}
