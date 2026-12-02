# Managed WSLC configuration

The managed package reads config/enterprisesi.package.json. The current implementation uses Ollama as the model runtime and LiteLLM as the API gateway. Their names appear in the configuration keys and paths below.

| Setting | Managed package usage |
| --- | --- |
| InstallRoot, ProgramDataRoot | Default to C:\Program Files\EnterpriseSI and C:\ProgramData\EnterpriseSI. |
| ServiceAccountName | Local Windows service identity, svc_EnterpriseSI by default. |
| RuntimeServiceName, RuntimePipeName | Windows management service and its named pipe. Both default to EnterpriseSI-Manager. |
| RuntimeAuthorizedGroup | Local group authorized to control the manager. Defaults to EnterpriseSI-Manager-Users. |
| WslDistroName, WSLCNetworkName | Managed WSL distribution and internal network. Both default to EnterpriseSI. |
| OllamaServiceName, LiteLLMServiceName | Container names for the model runtime and API gateway, respectively. |
| OllamaEndpoint | Internal model runtime address. Defaults to http://EnterpriseSI-Ollama:11434. |
| LiteLLMEndpoint | API gateway address. Use http://127.0.0.1:4000 to match the manager's host binding. |
| WslInstallerRelativePath, UbuntuRootfsRelativePath, OllamaImageTarRelativePath, LiteLLMImageTarRelativePath | Local package artifact paths. Keep these aligned with the release dependency lock. |
| OllamaImageReference, LiteLLMImageReference | Model runtime and API gateway image references. Release builds require matching digest pins in the lock. |
| RuntimeModelPullsEnabled | Required to be false. Deliver approved model files offline. |
| RequireLiteLLMApiKey | Keep true for the managed gateway. |
| FirewallRulePrefix | Prefix for package-owned firewall rules. |

Install and repair use [the shared API gateway settings](../../config/litellm.shared.yaml) and the approved-model list to build the gateway configuration. They generate Config\runtime-broker.json and Config\litellm.config.yaml under ProgramData. The gateway master key is stored at Secrets\litellm-master-key.txt. Define model aliases in config/approved-models.example.json in the package content before installing or repairing. Protect secret files and use the authorized provisioning process to distribute inference credentials.

The installed package version is recorded at HKLM:\Software\EnterpriseSI\LocalRuntimeGateway.
