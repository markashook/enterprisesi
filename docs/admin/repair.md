# Repair the managed WSLC package

Run repair from the extracted distribution in an elevated 64-bit PowerShell session. Use the files for the installed version. If wslc.exe is missing, rerun the [offline installer](install.md).

```powershell
.\scripts\Repair-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json -Verbose
```

Repair restores directories, permissions, the local service account and group, the managed runtime payload, and firewall rules. It preserves the installed device settings and approved list, then restarts [`EnterpriseSI-Manager`](../engineering/architecture.md#manager-service). For changes to the device setting, approved aliases, or model sidecars, follow the [startup configuration instructions](configuration.md). Recreating a missing runtime service requires the approved service-account password supplied as a SecureString. Repair preserves the WSL distro and [Model Store](../engineering/architecture.md#model-store).

Check C:\ProgramData\EnterpriseSI\Logs\Repair\repair.log. Run [validation and health checks](troubleshooting.md) before returning the workstation to use.
