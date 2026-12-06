# Managed WSLC threat model

The managed workstation hosts an authenticated [API Gateway](../engineering/architecture.md#api-gateway) and an [Inference Runtime](../engineering/architecture.md#inference-runtime) in WSLC containers. [`EnterpriseSI-Manager`](../engineering/architecture.md#manager-service) is the Windows service responsible for local runtime management. Treat workstation administrators, the Windows servicing environment, and the release build and software-distribution operators as trusted.

| Risk | Control or deployment check |
| --- | --- |
| LAN access to inference | Publish only the [API Gateway](../engineering/architecture.md#api-gateway) on host loopback. Check listening addresses on the target host and confirm the [Inference Runtime](../engineering/architecture.md#inference-runtime) has no host port. |
| Unauthorized [API Gateway](../engineering/architecture.md#api-gateway) requests | Protect the [API Gateway](../engineering/architecture.md#api-gateway) key in the Windows Secrets directory and verify unauthenticated requests are rejected. |
| Unauthorized runtime management | Restrict membership of EnterpriseSI-Manager-Users and validate authorized and unauthorized named-pipe access on the target. |
| Unapproved models | Deliver model files offline, govern model aliases, and restrict write access to model and configuration directories. |
| Supply chain substitution | Verify the release pins, detached package checksum, and the artifact hashes embedded in the package. |
| Local tampering | Use a dedicated service identity, Windows ACLs, and the managed host baseline. Confirm effective permissions after install and repair. |
| Data exposure through logs or diagnostics | Restrict access to runtime event logs, request diagnostics and configuration. Keep key values out of tickets and diagnostic output. |

Use the [firewall guide](firewall.md), [configuration reference](configuration.md), and [release verification guide](../ci/supply-chain.md) during deployment review.
