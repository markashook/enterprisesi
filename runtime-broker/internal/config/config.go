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
	DistroName                 string           `json:"distro_name"`
	RuntimeRoot                string           `json:"runtime_root"`
	WSLCPath                   string           `json:"wslc_path"`
	WSLCSession                string           `json:"wslc_session,omitempty"`
	RootFSPath                 string           `json:"ubuntu_rootfs_path"`
	ApiGatewayImageTar         string           `json:"api_gateway_image_tar"`
	PipeName                   string           `json:"pipe_name"`
	NetworkName                string           `json:"network_name"`
	InferenceRuntimeContainer  string           `json:"inference_runtime_container"`
	ApiGatewayContainer        string           `json:"api_gateway_container"`
	ApiGatewayPort             int              `json:"api_gateway_port"`
	ApiGatewayImage            string           `json:"api_gateway_image"`
	AuthorizedGroup            string           `json:"authorized_group"`
	MonitorIntervalSec         int              `json:"monitor_interval_seconds"`
	ApiGatewayConfigPath       string           `json:"api_gateway_config_path"`
	ApiGatewayKeyPath          string           `json:"api_gateway_key_path"`
	InferenceRuntimeImages     map[string]Image `json:"inference_runtime_images"`
	InferenceRuntimeDevicePath string           `json:"inference_runtime_device_path"`
	StartupScriptPath          string           `json:"startup_script_path"`
	GeneratedConfigDirectory   string           `json:"generated_config_directory"`
	ModelStorePath             string           `json:"model_store_path"`
	InferenceRuntimeConfigPath string           `json:"inference_runtime_config_path"`
}

func Defaults() Config {
	return Config{
		DistroName:                "EnterpriseSI",
		RuntimeRoot:               `C:\ProgramData\EnterpriseSI\Runtime`,
		WSLCPath:                  `C:\Program Files\WSL\wslc.exe`,
		RootFSPath:                `C:\Program Files\EnterpriseSI\vendor\wsl\ubuntu-enterprisesi-rootfs.tar`,
		ApiGatewayImageTar:        `C:\Program Files\EnterpriseSI\vendor\wslc\api-gateway.tar`,
		PipeName:                  ManagerServiceName,
		NetworkName:               "EnterpriseSI",
		InferenceRuntimeContainer: "EnterpriseSI-InferenceRuntime",
		ApiGatewayContainer:       "EnterpriseSI-ApiGateway",
		ApiGatewayPort:            4000,
		ApiGatewayImage:           "enterprisesi/api-gateway:placeholder",
		AuthorizedGroup:           ManagerServiceName + "-Users",
		MonitorIntervalSec:        5,
		ApiGatewayConfigPath:      `C:\ProgramData\EnterpriseSI\Config\api-gateway.config.yaml`,
		ApiGatewayKeyPath:         `C:\ProgramData\EnterpriseSI\Secrets\api-gateway-master-key.txt`,
		ModelStorePath:            `C:\ProgramData\EnterpriseSI\Models`,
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
	if cfg.StartupScriptPath == "" || cfg.InferenceRuntimeDevicePath == "" || cfg.GeneratedConfigDirectory == "" ||
		cfg.InferenceRuntimeConfigPath == "" {
		return Config{}, errors.New("startup configuration paths are missing; install or repair using the current package")
	}
	if cfg.DistroName == "" || cfg.RuntimeRoot == "" || cfg.WSLCPath == "" ||
		cfg.PipeName == "" || cfg.NetworkName == "" || cfg.AuthorizedGroup == "" ||
		cfg.RootFSPath == "" || cfg.ApiGatewayImageTar == "" {
		return Config{}, errors.New("runtime broker config contains missing required values")
	}
	for _, device := range []string{"cpu", "cuda-ada", "cuda-blackwell"} {
		image := cfg.InferenceRuntimeImages[device]
		if image.Reference == "" || image.Tar == "" {
			return Config{}, fmt.Errorf("bundled image configuration for %s is missing", device)
		}
	}
	if cfg.MonitorIntervalSec < 1 {
		return Config{}, errors.New("monitor_interval_seconds must be at least 1")
	}
	if cfg.ApiGatewayPort < 1 || cfg.ApiGatewayPort > 65535 {
		return Config{}, errors.New("api_gateway_port must be between 1 and 65535")
	}
	if !filepath.IsAbs(cfg.RuntimeRoot) {
		return Config{}, errors.New("runtime_root must be an absolute Windows path")
	}
	return cfg, nil
}
