package supervisor

import (
	"context"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"testing"

	"github.com/markashook/enterprisesi/runtime-broker/internal/config"
)

func TestStartupRendersInstalledSettings(t *testing.T) {
	if runtime.GOOS != "windows" {
		t.Skip("startup renderer uses Windows PowerShell")
	}
	cfg := config.Defaults()
	cfg.RuntimeRoot = t.TempDir()
	cfg.GeneratedConfigDirectory = filepath.Join(cfg.RuntimeRoot, "State", "RuntimeConfig")
	startupScript, err := filepath.Abs(filepath.Join("..", "..", "..", "scripts", "Initialize-EnterpriseSIRuntimeConfiguration.ps1"))
	if err != nil {
		t.Fatal(err)
	}
	cfg.StartupScriptPath = startupScript
	cfg.InferenceRuntimeDevicePath = filepath.Join(cfg.RuntimeRoot, "Config", "inference-runtime-device.json")
	cfg.InferenceRuntimeImages = map[string]config.Image{"cpu": {Reference: "test:cpu", Tar: "cpu.tar"}}
	for path, content := range map[string]string{
		cfg.InferenceRuntimeDevicePath:                                   `{"device":"cpu"}`,
		filepath.Join(cfg.RuntimeRoot, "Config", "approved-models.json"): `{"Models":[]}`,
	} {
		if err := os.MkdirAll(filepath.Dir(path), 0700); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte(content), 0600); err != nil {
			t.Fatal(err)
		}
	}
	selection, err := New(cfg).configureStartup(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if selection.enabled || selection.device != "cpu" || selection.image.Reference != "test:cpu" {
		t.Fatalf("unexpected startup configuration: %+v", selection)
	}
	if _, err := os.Stat(filepath.Join(cfg.GeneratedConfigDirectory, "api-gateway.config.yaml")); err != nil {
		t.Fatal(err)
	}
}

func TestApiGatewayLaunchUsesConfiguredLoopbackPort(t *testing.T) {
	cfg := config.Defaults()
	cfg.ApiGatewayPort = 4300
	cfg.ApiGatewayKeyPath = filepath.Join(t.TempDir(), "unused-key")
	supervisor := New(cfg)
	args := supervisor.containerRunArgs(cfg.ApiGatewayContainer, modelRuntime{})
	if index := slices.Index(args, "--publish"); index < 0 || args[index+1] != "127.0.0.1:4300:4000" {
		t.Fatalf("expected the configured host port to map to the gateway container port, got %q", args)
	}
	if address := supervisor.apiGatewayAddress(); address != "127.0.0.1:4300" {
		t.Fatalf("unexpected readiness address %q", address)
	}
}

func TestModelRuntimeLaunch(t *testing.T) {
	cfg := config.Defaults()
	cfg.InferenceRuntimeConfigPath = `C:\Program Data\EnterpriseSI\Config\inference-runtime.toml`
	for _, device := range []string{"cpu", "cuda-ampere", "cuda-ada", "cuda-blackwell"} {
		useCUDA := device != "cpu"
		runtime := modelRuntime{device: device, image: config.Image{Reference: "test-runtime:" + device}}
		args := New(cfg).containerRunArgs(cfg.InferenceRuntimeContainer, runtime)
		if slices.Contains(args, "--publish") {
			t.Fatal("model runtime must stay on the internal network")
		}
		if slices.Contains(args, "--gpus") != useCUDA {
			t.Fatalf("incorrect GPU arguments for CUDA=%t: %q", useCUDA, args)
		}
		for _, required := range []string{
			cfg.ModelStorePath + ":/models:ro",
			cfg.InferenceRuntimeConfigPath + ":/inference-runtime.toml:ro",
			"HF_HUB_OFFLINE=1",
		} {
			if !slices.Contains(args, required) {
				t.Fatalf("missing runtime argument %q", required)
			}
		}
		command := args[len(args)-4:]
		if !slices.Equal(command, []string{runtime.image.Reference, "from-config", "-f", "/inference-runtime.toml"}) {
			t.Fatalf("incorrect runtime command: %q", command)
		}
	}
}

func TestDeviceSelectionReloadsAtStartup(t *testing.T) {
	cfg := config.Defaults()
	cfg.InferenceRuntimeDevicePath = filepath.Join(t.TempDir(), "inference-runtime-device.json")
	cfg.InferenceRuntimeImages = map[string]config.Image{
		"cpu":            {Reference: "test:cpu", Tar: "cpu.tar"},
		"cuda-ampere":    {Reference: "test:ampere", Tar: "ampere.tar"},
		"cuda-ada":       {Reference: "test:ada", Tar: "ada.tar"},
		"cuda-blackwell": {Reference: "test:blackwell", Tar: "blackwell.tar"},
	}
	s := New(cfg)
	for _, want := range []string{"cpu", "cuda-ampere", "cuda-ada", "cuda-blackwell"} {
		if err := os.WriteFile(cfg.InferenceRuntimeDevicePath, []byte(`{"device":"`+want+`"}`), 0600); err != nil {
			t.Fatal(err)
		}
		device, image, err := s.readModelDevice()
		if err != nil || device != want || image != cfg.InferenceRuntimeImages[want] {
			t.Fatalf("device=%q, image=%+v, err=%v; want %q", device, image, err, want)
		}
	}
	if err := os.WriteFile(cfg.InferenceRuntimeDevicePath, []byte(`{"device":"unknown"}`), 0600); err != nil {
		t.Fatal(err)
	}
	if _, _, err := s.readModelDevice(); err == nil {
		t.Fatal("expected invalid device to fail before launch")
	}
}
