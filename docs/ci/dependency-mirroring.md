# Managed release dependency mirroring

Use [the release dependency lock](../../manifest/dependencies.lock.json) as the record for the Windows WSL MSI, Ubuntu rootfs, model runtime and API gateway image tars, and EnterpriseSI-Manager executable.

- Approve exact artifact bytes and record their SHA256 hashes.
- Reference both container images by digest in the lock and in the managed package configuration.
- Mirror artifacts to approved storage without changing their bytes. Stage the approved files at the vendor paths declared in the lock.
- Run the release build after staging. It checks lock metadata before attempting to acquire missing dependencies, verifies staged contents, and writes the checksums into the release ZIP.
