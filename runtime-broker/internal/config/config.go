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

type Config struct {
	DistroName         string `json:"distro_name"`
	RuntimeRoot        string `json:"runtime_root"`
	WSLCPath           string `json:"wslc_path"`
	WSLCSession        string `json:"wslc_session,omitempty"`
	RootFSPath         string `json:"ubuntu_rootfs_path"`
	OllamaImageTar     string `json:"ollama_image_tar"`
	LiteLLMImageTar    string `json:"litellm_image_tar"`
	PipeName           string `json:"pipe_name"`
	NetworkName        string `json:"network_name"`
	OllamaContainer    string `json:"ollama_container"`
	LiteLLMContainer   string `json:"litellm_container"`
	OllamaImage        string `json:"ollama_image"`
	LiteLLMImage       string `json:"litellm_image"`
	AuthorizedGroup    string `json:"authorized_group"`
	MonitorIntervalSec int    `json:"monitor_interval_seconds"`
	LiteLLMConfigPath  string `json:"litellm_config_path"`
	LiteLLMKeyPath     string `json:"litellm_key_path"`
	OllamaModelsPath   string `json:"ollama_models_path"`
}

func Defaults() Config {
	return Config{
		DistroName:         "EnterpriseSI",
		RuntimeRoot:        `C:\ProgramData\EnterpriseSI\Runtime`,
		WSLCPath:           `C:\Program Files\WSL\wslc.exe`,
		RootFSPath:         `C:\Program Files\EnterpriseSI\vendor\wsl\ubuntu-enterprisesi-rootfs.tar`,
		OllamaImageTar:     `C:\Program Files\EnterpriseSI\vendor\wslc\ollama.tar`,
		LiteLLMImageTar:    `C:\Program Files\EnterpriseSI\vendor\wslc\litellm.tar`,
		PipeName:           ManagerServiceName,
		NetworkName:        "EnterpriseSI",
		OllamaContainer:    "EnterpriseSI-Ollama",
		LiteLLMContainer:   "EnterpriseSI-LiteLLM",
		OllamaImage:        "enterprisesi/ollama:placeholder",
		LiteLLMImage:       "enterprisesi/litellm:placeholder",
		AuthorizedGroup:    ManagerServiceName + "-Users",
		MonitorIntervalSec: 5,
		LiteLLMConfigPath:  `C:\ProgramData\EnterpriseSI\Config\litellm.config.yaml`,
		LiteLLMKeyPath:     `C:\ProgramData\EnterpriseSI\Secrets\litellm-master-key.txt`,
		OllamaModelsPath:   `C:\ProgramData\EnterpriseSI\Models`,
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
	if cfg.DistroName == "" || cfg.RuntimeRoot == "" || cfg.WSLCPath == "" ||
		cfg.PipeName == "" || cfg.NetworkName == "" || cfg.AuthorizedGroup == "" ||
		cfg.RootFSPath == "" || cfg.OllamaImageTar == "" || cfg.LiteLLMImageTar == "" {
		return Config{}, errors.New("runtime broker config contains missing required values")
	}
	if cfg.MonitorIntervalSec < 1 {
		return Config{}, errors.New("monitor_interval_seconds must be at least 1")
	}
	if !filepath.IsAbs(cfg.RuntimeRoot) {
		return Config{}, errors.New("runtime_root must be an absolute Windows path")
	}
	return cfg, nil
}
