# CI/CD Documentation

## Overview

This directory contains documentation for the CI/CD pipeline and release process.

The package/release workflows target the offline native Windows package. The
[WSL2 lab stack](../../deployments/wsl2/README.md) is configured separately and
requires container-runtime validation; its images/models are not bundled by
these release workflows.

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
