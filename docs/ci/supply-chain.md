# Managed release integrity

Release builds require a valid SHA256 for every bundled dependency and matching digest-pinned image references for the model runtime and API gateway in the package configuration and dependency lock. The verifier rejects missing files, unexpected mappings, and checksum mismatches. The resulting ZIP contains the dependencies and a generated manifest/hashes.sha256, and the build emits a SHA256 sidecar for the ZIP.

Obtain approved artifact bytes through [dependency mirroring](dependency-mirroring.md). A rootfs export, image export, or local broker build can produce bytes that differ from the approved files. Use the staged approved artifact when that happens. The checked-in draft lock still needs approved production pins and hashes before release.

The build emits an SPDX inventory from available package metadata. Review its component coverage before distributing the package. Model files are delivered separately through the [offline model policy](../admin/model-policy.md).

Offline target deployment uses the bundled WSL MSI and Windows feature content already available to Windows servicing.
