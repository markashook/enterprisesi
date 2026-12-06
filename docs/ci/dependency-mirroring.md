# Managed release dependency mirroring

Use [the release dependency lock](../../manifest/dependencies.lock.json) as the record for the Windows WSL MSI, Ubuntu rootfs, [Inference Runtime](../engineering/architecture.md#inference-runtime) and [API Gateway](../engineering/architecture.md#api-gateway) image tars, and [`EnterpriseSI-Manager`](../engineering/architecture.md#manager-service) executable.

- Approve exact artifact bytes and record their SHA256 hashes.
- Reference every container image by digest in the lock and in the managed package configuration. Stage the [API Gateway](../engineering/architecture.md#api-gateway) image and the [Inference Runtime](../engineering/architecture.md#inference-runtime) images for CPU, workstation Ampere, Ada, and workstation Blackwell in the same offline bundle.
- Mirror artifacts to approved storage without changing their bytes. Stage the approved files at the vendor paths declared in the lock.
- Run the release build after staging. It checks lock metadata before attempting to acquire missing dependencies, verifies staged contents, and writes the checksums into the release ZIP.
