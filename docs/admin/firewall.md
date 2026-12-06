# Managed WSLC firewall and network boundaries

The [Manager Service](../engineering/architecture.md#manager-service) publishes the [API Gateway](../engineering/architecture.md#api-gateway) on `127.0.0.1` using the port in `ApiGatewayEndpoint`. The default host address is `127.0.0.1:4000`. The [Inference Runtime](../engineering/architecture.md#inference-runtime) listens inside the dedicated WSLC network on port `1234` with no host mapping. Verify this boundary on the deployment host as part of [validation](troubleshooting.md).

The [package firewall policy](../../config/firewall.policy.json) defines two Windows inbound rules for the configured [API Gateway](../engineering/architecture.md#api-gateway) port. The block rule is configured with remote address any, and the allow rule specifies 127.0.0.1. Host loopback binding and the WSLC host-port mapping are the primary exposure controls. Firewall rules do not establish isolation between processes on the same workstation. A local administrator can change them.

```powershell
Get-NetFirewallRule -Name 'EnterpriseSI-*' | Format-Table -AutoSize
```

Uninstall removes firewall rules with the configured package prefix.
