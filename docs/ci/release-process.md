# CI/CD Documentation

## Overview

This directory contains documentation for the CI/CD pipeline and release process.

The package/release workflows target the offline native Windows package. The
MECM package uses the WSLC runtime.

Build a source/package-development ZIP:

```powershell
.\packaging\Build-Package.ps1
```

Build a production release ZIP. When artifacts are missing, `Build-Package.ps1`
retrieves the pinned WSL installer and image/rootfs content from the internet:

```powershell
.\packaging\Build-Package.ps1 -Release
```

CI also renders the Docker and Podman Compose configurations and runs isolated
provisioning/migration tests:

```powershell
python -B -m unittest discover -s tests -p test_wsl_deployment.py -v
```

These require a Compose CLI and Bash, not a running engine or model downloads.
Pester covers environment generation, resource
budgets, and orchestration guards. GPU inference still requires target-host
integration validation.

## Contents

| Document | Description |
|----------|-------------|
| [release-process.md](release-process.md) | How to create a release |
| [dependency-mirroring.md](dependency-mirroring.md) | How to mirror upstream dependencies |
| [supply-chain.md](supply-chain.md) | Supply chain security practices |
