# Uninstall Guide

This script manages native Windows services only. Stop/remove WSL2 containers
using the [container guide](../../deployments/wsl2/README.md#validate-troubleshoot-and-stop).
Compose `down` preserves named volumes unless `--volumes` is explicitly supplied.

## MECM/SCCM Uninstall Command

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Uninstall-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

## Manual Uninstall

```powershell
.\scripts\Uninstall-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

## Default Behavior

By default, uninstall:
- Stops both services
- Removes both services
- Removes package-owned firewall rules (those with prefix `EnterpriseSI-`)
- Removes `C:\Program Files\EnterpriseSI` runtime files
- **Preserves** `C:\ProgramData\EnterpriseSI` (including logs, config, models reference)
- **Disables** (does not delete) the `svc_EnterpriseSI` service account
- Does NOT remove model content

## Optional Parameters

To also remove ProgramData:
```powershell
.\scripts\Uninstall-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json -RemoveProgramData
```

To also remove the service account:
```powershell
.\scripts\Uninstall-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json -RemoveServiceAccount
```

## Important Notes

- **Model content is never removed** by this script. Model packages must be uninstalled separately.
- **User client software** (Open WebUI, Continue.dev, etc.) is not managed by this package and will not be removed.
- Only firewall rules with the `EnterpriseSI-` prefix are removed. Unrelated rules are never touched.

## Log File

Uninstall log: `C:\ProgramData\EnterpriseSI\Logs\Uninstall\uninstall.log`
