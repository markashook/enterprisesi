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
	cfg.MistralRSDevicePath = filepath.Join(cfg.RuntimeRoot, "Config", "mistralrs-device.json")
	cfg.MistralRSImages = map[string]config.Image{"cpu": {Reference: "test:cpu", Tar: "cpu.tar"}}
	for path, content := range map[string]string{
		cfg.MistralRSDevicePath: `{"device":"cpu"}`,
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
	if _, err := os.Stat(filepath.Join(cfg.GeneratedConfigDirectory, "litellm.config.yaml")); err != nil {
		t.Fatal(err)
	}
}

func TestModelRuntimeLaunch(t *testing.T) {
	cfg := config.Defaults()
	cfg.MistralRSConfigPath = `C:\Program Data\EnterpriseSI\Config\mistralrs.toml`
	for _, device := range []string{"cpu", "cuda-ada", "cuda-blackwell"} {
		useCUDA := device != "cpu"
		runtime := modelRuntime{device: device, image: config.Image{Reference: "test-runtime:" + device}}
		args := New(cfg).containerRunArgs(cfg.MistralRSContainer, runtime)
		if slices.Contains(args, "--publish") {
			t.Fatal("model runtime must stay on the internal network")
		}
		if slices.Contains(args, "--gpus") != useCUDA {
			t.Fatalf("incorrect GPU arguments for CUDA=%t: %q", useCUDA, args)
		}
		for _, required := range []string{
			cfg.MistralRSModelsPath + ":/models:ro",
			cfg.MistralRSConfigPath + ":/mistralrs.toml:ro",
			"HF_HUB_OFFLINE=1",
		} {
			if !slices.Contains(args, required) {
				t.Fatalf("missing runtime argument %q", required)
			}
		}
		command := args[len(args)-4:]
		if !slices.Equal(command, []string{runtime.image.Reference, "from-config", "-f", "/mistralrs.toml"}) {
			t.Fatalf("incorrect runtime command: %q", command)
		}
	}
}

func TestDeviceSelectionReloadsAtStartup(t *testing.T) {
	cfg := config.Defaults()
	cfg.MistralRSDevicePath = filepath.Join(t.TempDir(), "mistralrs-device.json")
	cfg.MistralRSImages = map[string]config.Image{
		"cpu":            {Reference: "test:cpu", Tar: "cpu.tar"},
		"cuda-ada":       {Reference: "test:ada", Tar: "ada.tar"},
		"cuda-blackwell": {Reference: "test:blackwell", Tar: "blackwell.tar"},
	}
	s := New(cfg)
	for _, want := range []string{"cpu", "cuda-ada", "cuda-blackwell"} {
		if err := os.WriteFile(cfg.MistralRSDevicePath, []byte(`{"device":"`+want+`"}`), 0600); err != nil {
			t.Fatal(err)
		}
		device, image, err := s.readModelDevice()
		if err != nil || device != want || image != cfg.MistralRSImages[want] {
			t.Fatalf("device=%q, image=%+v, err=%v; want %q", device, image, err, want)
		}
	}
	if err := os.WriteFile(cfg.MistralRSDevicePath, []byte(`{"device":"unknown"}`), 0600); err != nil {
		t.Fatal(err)
	}
	if _, _, err := s.readModelDevice(); err == nil {
		t.Fatal("expected invalid device to fail before launch")
	}
}
