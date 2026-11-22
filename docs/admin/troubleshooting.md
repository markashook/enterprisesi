# Troubleshooting Guide

The commands below target native Windows services. For WSL2 containers, use the
[container diagnostics](../../deployments/wsl2/README.md#validate-troubleshoot-and-stop):
inspect Compose health and model-init logs, verify the selected runtime's GPU
configuration, and test a gateway chat. Windows service validation does not
validate the container deployment.

## Checking Service Status

```powershell
Get-Service -Name 'EnterpriseSI-Ollama', 'EnterpriseSI-LiteLLM' | Format-Table -AutoSize
```

## Running Validation

```powershell
.\scripts\Test-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json -Verbose
```

## Running Health Check

```powershell
.\scripts\Get-EnterpriseSIHealth.ps1 -Verbose
```

## Common Issues

### Services not starting

1. Check the install log: `C:\ProgramData\EnterpriseSI\Logs\Install\install.log`
2. Check Windows Event Log: `Get-EventLog -LogName System -Source 'Service Control Manager' -Newest 20`
3. Verify vendor binaries are present in `C:\Program Files\EnterpriseSI\`
4. Run repair: `.\scripts\Repair-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json`

### LiteLLM returns 401 Unauthorized

This is correct behavior for unauthenticated requests. Ensure your client is sending the correct API key.

See [user documentation](../../user/api-key-use.md) for how to configure the API key in your client.

### LiteLLM returns 404 for model name

The requested model alias is not in the approved models list. Check:
- `C:\ProgramData\EnterpriseSI\Config\approved-models.json`
- Ensure the model alias matches exactly (case-sensitive)

### Validation shows WARN for loopback firewall isolation

This is expected. Windows Firewall cannot guarantee per-process loopback isolation. The primary protection is the loopback-only service binding. See [firewall.md](firewall.md) for details.

### Service account issues

1. Check if `svc_EnterpriseSI` exists: `Get-LocalUser -Name svc_EnterpriseSI`
2. Check if account is enabled: `(Get-LocalUser -Name svc_EnterpriseSI).Enabled`
3. Run repair to restore the account

### ACL validation fails

Run repair to restore ACLs:
```powershell
.\scripts\Repair-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

### MECM/SCCM detection not working

Verify:
1. Registry key exists: `Get-Item 'HKLM:\Software\EnterpriseSI\LocalRuntimeGateway'`
2. PackageVersion matches VERSION file
3. Both services exist: `Get-Service -Name 'EnterpriseSI-*'`
4. Install root exists: `Test-Path 'C:\Program Files\EnterpriseSI'`

### Log file locations

| Operation | Log Path |
|-----------|----------|
| Install | `C:\ProgramData\EnterpriseSI\Logs\Install\install.log` |
| Repair | `C:\ProgramData\EnterpriseSI\Logs\Repair\repair.log` |
| Uninstall | `C:\ProgramData\EnterpriseSI\Logs\Uninstall\uninstall.log` |
| LiteLLM runtime | `C:\ProgramData\EnterpriseSI\Logs\LiteLLM\` |
| Ollama runtime | `C:\ProgramData\EnterpriseSI\Logs\Ollama\` |
