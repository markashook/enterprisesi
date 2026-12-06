# Install the managed WSLC package

Use an elevated 64-bit PowerShell session from the extracted, verified release package. The target must support the bundled WSL version and WSLC and have hardware virtualization available. [MECM application notes](../../packaging/mecm/application-notes.md) describe deployment through Configuration Manager.

The installer checks the package, installs the bundled WSL MSI if WSLC is missing, and enables Virtual Machine Platform using local Windows feature content. If Windows needs to restart, the installer exits with code 3010 before configuring the [Manager Service](../engineering/architecture.md#manager-service). Restart and rerun the same install command to complete deployment. [Microsoft WSL offline installation](https://learn.microsoft.com/en-us/windows/wsl/install#offline-install)

```powershell
.\scripts\Install-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

Supply the service-account password and [API Gateway](../engineering/architecture.md#api-gateway) key through the approved deployment mechanism if using managed values. The parameters are SecureString values. For a manual install, prompt locally instead of embedding credentials in the command:

```powershell
$password = Read-Host -AsSecureString 'Service account password'
$key = Read-Host -AsSecureString 'API Gateway key'
.\scripts\Install-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json -ServiceAccountPassword $password -ApiGatewayApiKey $key
```

The installer stages the bundled Ubuntu rootfs, WSLC image tars, and management executable, applies host permissions and firewall rules, and starts [`EnterpriseSI-Manager`](../engineering/architecture.md#manager-service). The [Manager Service](../engineering/architecture.md#manager-service) imports the distro and images and starts the WSLC containers. The installer validates the deployment before recording the installed version. Deliver model contents separately using the [offline model policy](model-policy.md).

When upgrading, use the new package configuration. Install or repair replaces the previous default management service. It renames the previous default access group if the new group is absent, preserving its membership. If both groups already exist, review which users should have access to the new group. The WSL distro and offline models stay in place.

Retain the prior package and configuration for rollback. The [Manager Service](../engineering/architecture.md#manager-service) replaces containers deployed with the previous default names. When upgrading from the legacy [Inference Runtime](../engineering/architecture.md#inference-runtime) that used Ollama, pause [Model Store](../engineering/architecture.md#model-store) updates while staging verified SafeTensors checkpoints in new folders under the existing `Models` directory. Keep existing files and verify the new folders before enabling their aliases. To roll back, uninstall the new package with default retention and use the prior package and its model configuration.

```powershell
.\scripts\Test-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

Check C:\ProgramData\EnterpriseSI\Logs\Install\install.log and run an authenticated chat with an approved installed model before accepting the deployment.
