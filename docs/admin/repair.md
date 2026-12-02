# Repair the managed WSLC package

Run repair from the extracted distribution in an elevated 64-bit PowerShell session. Use the files for the installed version. If wslc.exe is missing, rerun the [offline installer](install.md).

```powershell
.\scripts\Repair-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json -Verbose
```

Repair restores directories, permissions, the local service account and group, the managed runtime payload, manager and API gateway configuration and firewall rules. It stops and starts EnterpriseSI-Manager when restoring its payload, which can interrupt inference. Recreating a missing runtime service requires the approved service-account password supplied as a SecureString. Repair preserves the WSL distro and offline model directory.

Check C:\ProgramData\EnterpriseSI\Logs\Repair\repair.log. Run [validation and health checks](troubleshooting.md) before returning the workstation to use.
