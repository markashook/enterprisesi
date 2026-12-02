# Managed WSLC firewall and network boundaries

The manager publishes the API gateway on host 127.0.0.1:4000. The model runtime listens inside the dedicated WSLC network on port 11434, and the manager omits a host mapping for that port. Verify this boundary on the deployment host as part of [validation](troubleshooting.md).

The [package firewall policy](../../config/firewall.policy.json) declares two Windows inbound rules for TCP 4000. The block rule is configured with remote address any, and the allow rule specifies 127.0.0.1. Host loopback binding and the WSLC host-port mapping are the primary exposure controls. Firewall rules do not establish isolation between processes on the same workstation. A local administrator can change them.

```powershell
Get-NetFirewallRule -Name 'EnterpriseSI-*' | Format-Table -AutoSize
```

Uninstall removes firewall rules with the configured package prefix.
