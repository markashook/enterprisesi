# Managing the EnterpriseSI WSLC package

The MECM package runs the [Inference Runtime](../engineering/architecture.md#inference-runtime) and [API Gateway](../engineering/architecture.md#api-gateway) in a dedicated WSLC environment supervised by the [Manager Service](../engineering/architecture.md#manager-service). The [API Gateway](../engineering/architecture.md#api-gateway) publishes the authenticated API on the configured loopback port, which defaults to `127.0.0.1:4000`. The [Inference Runtime](../engineering/architecture.md#inference-runtime) is accessible within the internal WSLC network.

| Task | Guide |
| --- | --- |
| Deploy through Configuration Manager | [MECM application notes](../../packaging/mecm/application-notes.md) |
| Install, repair, or uninstall | [Install](install.md) · [Repair](repair.md) · [Uninstall](uninstall.md) |
| Configure the package and model aliases | [Configuration](configuration.md) · [Model policy](model-policy.md) |
| Check the deployment and investigate failures | [Troubleshooting](troubleshooting.md) |
| Review trust boundaries and host controls | [Firewall](firewall.md) · [Threat model](threat-model.md) |

Package files are under C:\Program Files\EnterpriseSI. Configuration, secrets, logs, and offline model content are under C:\ProgramData\EnterpriseSI by default.
