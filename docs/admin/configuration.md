# Managed WSLC configuration

The managed package reads [enterprisesi.package.json](../../config/enterprisesi.package.json). It uses mistral.rs for model inference and LiteLLM as the API gateway.

| Setting | Managed package usage |
| --- | --- |
| InstallRoot, ProgramDataRoot | Default to C:\Program Files\EnterpriseSI and C:\ProgramData\EnterpriseSI. |
| ServiceAccountName | Local Windows service identity, svc_EnterpriseSI by default. |
| RuntimeServiceName, RuntimePipeName | Windows management service and its named pipe. Both default to EnterpriseSI-Manager. |
| RuntimeAuthorizedGroup | Local group authorized to control the manager. Defaults to EnterpriseSI-Manager-Users. |
| WslDistroName, WSLCNetworkName | Managed WSL distribution and internal network. Both default to EnterpriseSI. |
| MistralRSContainerName, LiteLLMServiceName | Container names for the model runtime and API gateway, respectively. |
| MistralRSDevice | Seeds the initial device setting. EnterpriseSI-Manager reads the installed startup settings each time it launches the containers. |
| MistralRSEndpoint | Internal model runtime address. Defaults to http://EnterpriseSI-MistralRS:1234. |
| LiteLLMEndpoint | API gateway address. Use http://127.0.0.1:4000 to match the manager's host binding. |
| WslInstallerRelativePath, UbuntuRootfsRelativePath, MistralRSImageTarRelativePath, LiteLLMImageTarRelativePath | Local package artifact paths. Keep these aligned with the release dependency lock. |
| MistralRSImageReference, MistralRSCudaAdaImageReference, MistralRSCudaBlackwellImageReference, LiteLLMImageReference | Offline CPU, CUDA Ada, CUDA Blackwell, and gateway image references. Release builds require matching digest pins in the lock. The CUDA images have their own matching `ImageTarRelativePath` settings. |
| RuntimeModelPullsEnabled | Required to be false. Deliver approved model files offline. |
| RequireLiteLLMApiKey | Keep true for the managed gateway. |
| FirewallRulePrefix | Prefix for package-owned firewall rules. |

Install and repair generate `Config\runtime-broker.json` and seed `Config\mistralrs-device.json` and `Config\approved-models.json` when those files are missing. At startup, the manager uses these inputs, the model sidecars, and the installed [shared API gateway settings](../../config/litellm.shared.yaml) to generate the runtime configuration under `State\RuntimeConfig`. The gateway master key is stored at `Secrets\litellm-master-key.txt`. [Offline model configuration](model-policy.md)

To change device mode, edit `C:\ProgramData\EnterpriseSI\Config\mistralrs-device.json` as an administrator. Set `device` to `cpu` (default), `cuda-ada` (SM 8.9), or `cuda-blackwell` (workstation SM 12.0). For example, `{"device":"cuda-ada"}` selects the bundled Ada image. Restart the manager to apply the change:

```powershell
Restart-Service -Name EnterpriseSI-Manager
```

Run the [validation script](../../scripts/Test-EnterpriseSI.ps1) to confirm the selected device and inference readiness after startup. Startup configuration errors appear in the manager's Application event log and validation output.

CUDA modes pass the GPU devices through WSLC and require a Windows NVIDIA driver with WSLC GPU support and CUDA 12.8 or newer. [WSL container GPU support](https://learn.microsoft.com/en-us/windows/wsl/wsl-container) · [mistral.rs container images](https://docs.mistralrs.dev/guides/deploy/docker/)

The installed package version is recorded at HKLM:\Software\EnterpriseSI\LocalRuntimeGateway.
