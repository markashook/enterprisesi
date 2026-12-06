# Install the managed WSLC package

Use an elevated 64-bit PowerShell session from the extracted, verified release package. The target must support the bundled WSL version and WSLC and have hardware virtualization available. [MECM application notes](../../packaging/mecm/application-notes.md) describe deployment through Configuration Manager.

The installer checks the package, installs the bundled WSL MSI if WSLC is missing, and enables Virtual Machine Platform using local Windows feature content. If Windows needs to restart, the installer exits with code 3010 before configuring the broker. Restart and rerun the same install command to complete deployment. [Microsoft WSL offline installation](https://learn.microsoft.com/en-us/windows/wsl/install#offline-install)

```powershell
.\scripts\Install-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

Supply the service-account password and gateway key through the approved deployment mechanism if using managed values. The parameters are SecureString values. For a manual install, prompt locally instead of embedding credentials in the command:

```powershell
$password = Read-Host -AsSecureString 'Service account password'
$key = Read-Host -AsSecureString 'API gateway key'
.\scripts\Install-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json -ServiceAccountPassword $password -LiteLLMApiKey $key
```

The installer stages the bundled Ubuntu rootfs, WSLC image tars, and management executable, applies host permissions and firewall rules, and starts EnterpriseSI-Manager. The manager imports the distro and images and starts the WSLC containers. The installer validates the deployment before recording the installed version. Deliver model contents separately using the [offline model policy](model-policy.md).

When upgrading, use the new package configuration. Install or repair replaces the previous default management service. It renames the previous default access group if the new group is absent, preserving its membership. If both groups already exist, review which users should have access to the new group. The WSL distro and offline models stay in place.

For an Ollama upgrade, retain the prior package and configuration for rollback. Stop model-store updates while staging verified SafeTensors checkpoints in new folders under the existing `Models` directory. Keep existing files and verify the new folders before enabling the corresponding aliases. The manager replaces the previous default Ollama container when applying the new configuration. To roll back, uninstall the new runtime with default retention and use the prior package and its model configuration.

```powershell
.\scripts\Test-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

Check C:\ProgramData\EnterpriseSI\Logs\Install\install.log and run an authenticated chat with an approved installed model before accepting the deployment.
