# Managed WSLC configuration

The managed package reads [enterprisesi.package.json](../../config/enterprisesi.package.json). The architecture identifies the current implementations of the [Inference Runtime](../engineering/architecture.md#inference-runtime) and [API Gateway](../engineering/architecture.md#api-gateway). [EnterpriseSI architecture](../engineering/architecture.md#application-management)

| Setting | Managed package usage |
| --- | --- |
| InstallRoot, ProgramDataRoot | Default to C:\Program Files\EnterpriseSI and C:\ProgramData\EnterpriseSI. |
| ServiceAccountName | Local Windows service identity, svc_EnterpriseSI by default. |
| RuntimeServiceName, RuntimePipeName | [Manager Service](../engineering/architecture.md#manager-service) and its named pipe. Both default to [`EnterpriseSI-Manager`](../engineering/architecture.md#manager-service). |
| RuntimeAuthorizedGroup | Local group authorized to control the [Manager Service](../engineering/architecture.md#manager-service). Defaults to EnterpriseSI-Manager-Users. |
| WslDistroName, WSLCNetworkName | Managed WSL distribution and internal network. Both default to EnterpriseSI. |
| InferenceRuntimeContainerName, ApiGatewayContainerName | Container names for the [Inference Runtime](../engineering/architecture.md#inference-runtime) and [API Gateway](../engineering/architecture.md#api-gateway), respectively. |
| InferenceRuntimeDevice | Seeds the initial device setting. [`EnterpriseSI-Manager`](../engineering/architecture.md#manager-service) reads the installed startup settings each time it launches the containers. |
| InferenceRuntimeEndpoint | Internal [Inference Runtime](../engineering/architecture.md#inference-runtime) address. Defaults to http://EnterpriseSI-InferenceRuntime:1234. |
| ApiGatewayEndpoint | Host address for the [API Gateway](../engineering/architecture.md#api-gateway). Set `http://127.0.0.1:<port>`. The default is `http://127.0.0.1:4000`. |
| WslInstallerRelativePath, UbuntuRootfsRelativePath, InferenceRuntimeImageTarRelativePath, ApiGatewayImageTarRelativePath | Local package artifact paths. Keep these aligned with the release dependency lock. |
| InferenceRuntimeImageReference, InferenceRuntimeCudaAmpereImageReference, InferenceRuntimeCudaAdaImageReference, InferenceRuntimeCudaBlackwellImageReference, ApiGatewayImageReference | Offline [Inference Runtime](../engineering/architecture.md#inference-runtime) and [API Gateway](../engineering/architecture.md#api-gateway) image references. Release builds require matching digest pins in the lock. Each image has a matching `ImageTarRelativePath` setting. |
| RuntimeModelPullsEnabled | Required to be false. Deliver approved model files offline. |
| RequireApiGatewayApiKey | Keep true for the managed [API Gateway](../engineering/architecture.md#api-gateway). |
| FirewallRulePrefix | Prefix for package-owned firewall rules. |

Install and repair generate `Config\runtime-broker.json` and seed `Config\inference-runtime-device.json` and `Config\approved-models.json` when those files are missing. At startup, the [Manager Service](../engineering/architecture.md#manager-service) uses these inputs, the model sidecars, and the installed [shared settings](../../config/api-gateway.shared.yaml) for the [API Gateway](../engineering/architecture.md#api-gateway) to generate the runtime configuration under `State\RuntimeConfig`. The [API Gateway](../engineering/architecture.md#api-gateway) master key is stored at `Secrets\api-gateway-master-key.txt`. [Offline model configuration](model-policy.md)

On upgrade, the package carries forward the previous device selection if the new device file is absent. The [Manager Service](../engineering/architecture.md#manager-service) can read the existing [API Gateway](../engineering/architecture.md#api-gateway) key at its prior path until a key is provisioned at the new path. [Upgrade procedure](install.md)

To change the [API Gateway](../engineering/architecture.md#api-gateway) port, set `ApiGatewayEndpoint` in the package configuration to an available TCP port on `127.0.0.1` and run [repair](repair.md) with that configuration. The host mapping and package firewall rules use the selected port. Update client base URLs and pass the same configuration when running validation or health checks.

To change device mode, edit `C:\ProgramData\EnterpriseSI\Config\inference-runtime-device.json` as an administrator.

| Device setting | Target |
| --- | --- |
| `cpu` | CPU (default) |
| `cuda-ampere` | Ampere SM 8.6, including GeForce RTX 30-series GPUs |
| `cuda-ada` | Ada SM 8.9 |
| `cuda-blackwell` | Workstation Blackwell SM 12.0 |

For example, `{"device":"cuda-ampere"}` selects the bundled Ampere SM 8.6 image. Restart the [Manager Service](../engineering/architecture.md#manager-service) to apply the change.

```powershell
Restart-Service -Name EnterpriseSI-Manager
```

Run the [validation script](../../scripts/Test-EnterpriseSI.ps1) to confirm the selected device and inference readiness after startup. Startup configuration errors appear in the [Manager Service](../engineering/architecture.md#manager-service)'s Application event log and validation output.

CUDA modes pass the GPU devices through WSLC. They require a supported GeForce or RTX GPU in WDDM mode with a Windows driver that supports CUDA 12.8 or newer. [NVIDIA CUDA on WSL requirements](https://docs.nvidia.com/cuda/wsl-user-guide/#wsl-system-requirements-and-limitations) · [Hardware support](https://docs.mistralrs.dev/reference/hardware-support/) for the [Inference Runtime](../engineering/architecture.md#inference-runtime)

The installed package version is recorded at HKLM:\Software\EnterpriseSI\LocalRuntimeGateway.
