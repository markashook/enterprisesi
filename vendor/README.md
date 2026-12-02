# Managed package dependencies

Stage the approved files at the paths listed in [the dependency lock](../manifest/dependencies.lock.json).

| Directory | Payload |
| --- | --- |
| vendor/wsl | WSL Windows MSI and Ubuntu rootfs |
| vendor/wslc | Model runtime and API gateway WSLC image tars |
| vendor/service-wrapper | EnterpriseSI-Manager executable |

Keep binary payloads out of source control. The [release integrity guide](../docs/ci/supply-chain.md) describes pins and hash verification.
