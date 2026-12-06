package config

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
)

const ManagerServiceName = "EnterpriseSI-Manager"

type Image struct {
	Reference string `json:"reference"`
	Tar       string `json:"tar"`
}

type Config struct {
	DistroName               string           `json:"distro_name"`
	RuntimeRoot              string           `json:"runtime_root"`
	WSLCPath                 string           `json:"wslc_path"`
	WSLCSession              string           `json:"wslc_session,omitempty"`
	RootFSPath               string           `json:"ubuntu_rootfs_path"`
	LiteLLMImageTar          string           `json:"litellm_image_tar"`
	PipeName                 string           `json:"pipe_name"`
	NetworkName              string           `json:"network_name"`
	MistralRSContainer       string           `json:"mistralrs_container"`
	LiteLLMContainer         string           `json:"litellm_container"`
	LiteLLMImage             string           `json:"litellm_image"`
	AuthorizedGroup          string           `json:"authorized_group"`
	MonitorIntervalSec       int              `json:"monitor_interval_seconds"`
	LiteLLMConfigPath        string           `json:"litellm_config_path"`
	LiteLLMKeyPath           string           `json:"litellm_key_path"`
	MistralRSImages          map[string]Image `json:"mistralrs_images"`
	MistralRSDevicePath      string           `json:"mistralrs_device_path"`
	StartupScriptPath        string           `json:"startup_script_path"`
	GeneratedConfigDirectory string           `json:"generated_config_directory"`
	MistralRSModelsPath      string           `json:"mistralrs_models_path"`
	MistralRSConfigPath      string           `json:"mistralrs_config_path"`
}

func Defaults() Config {
	return Config{
		DistroName:          "EnterpriseSI",
		RuntimeRoot:         `C:\ProgramData\EnterpriseSI\Runtime`,
		WSLCPath:            `C:\Program Files\WSL\wslc.exe`,
		RootFSPath:          `C:\Program Files\EnterpriseSI\vendor\wsl\ubuntu-enterprisesi-rootfs.tar`,
		LiteLLMImageTar:     `C:\Program Files\EnterpriseSI\vendor\wslc\litellm.tar`,
		PipeName:            ManagerServiceName,
		NetworkName:         "EnterpriseSI",
		MistralRSContainer:  "EnterpriseSI-MistralRS",
		LiteLLMContainer:    "EnterpriseSI-LiteLLM",
		LiteLLMImage:        "enterprisesi/litellm:placeholder",
		AuthorizedGroup:     ManagerServiceName + "-Users",
		MonitorIntervalSec:  5,
		LiteLLMConfigPath:   `C:\ProgramData\EnterpriseSI\Config\litellm.config.yaml`,
		LiteLLMKeyPath:      `C:\ProgramData\EnterpriseSI\Secrets\litellm-master-key.txt`,
		MistralRSModelsPath: `C:\ProgramData\EnterpriseSI\Models`,
	}
}

func Load(path string) (Config, error) {
	cfg := Defaults()
	data, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return cfg, fmt.Errorf("runtime broker config not found: %s", path)
	}
	if err != nil {
		return Config{}, err
	}
	data = bytes.TrimPrefix(data, []byte{0xef, 0xbb, 0xbf})
	if err := json.Unmarshal(data, &cfg); err != nil {
		return Config{}, fmt.Errorf("parse runtime broker config: %w", err)
	}
	if cfg.StartupScriptPath == "" || cfg.MistralRSDevicePath == "" || cfg.GeneratedConfigDirectory == "" ||
		cfg.MistralRSConfigPath == "" {
		return Config{}, errors.New("startup configuration paths are missing; install or repair using the current package")
	}
	if cfg.DistroName == "" || cfg.RuntimeRoot == "" || cfg.WSLCPath == "" ||
		cfg.PipeName == "" || cfg.NetworkName == "" || cfg.AuthorizedGroup == "" ||
		cfg.RootFSPath == "" || cfg.LiteLLMImageTar == "" {
		return Config{}, errors.New("runtime broker config contains missing required values")
	}
	for _, device := range []string{"cpu", "cuda-ada", "cuda-blackwell"} {
		image := cfg.MistralRSImages[device]
		if image.Reference == "" || image.Tar == "" {
			return Config{}, fmt.Errorf("bundled image configuration for %s is missing", device)
		}
	}
	if cfg.MonitorIntervalSec < 1 {
		return Config{}, errors.New("monitor_interval_seconds must be at least 1")
	}
	if !filepath.IsAbs(cfg.RuntimeRoot) {
		return Config{}, errors.New("runtime_root must be an absolute Windows path")
	}
	return cfg, nil
}
