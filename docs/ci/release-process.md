# CI/CD Documentation

## Overview

This directory contains documentation for the CI/CD pipeline and release process.

The package and release workflows target the managed MECM WSLC package.

Build a source/package-development ZIP:

```powershell
.\packaging\Build-Package.ps1
```

Build a verified release ZIP after recording approved pins and hashes and staging approved artifacts. See [dependency mirroring](dependency-mirroring.md):

```powershell
.\packaging\Build-Package.ps1 -Release
```

CI checks the managed endpoints, the offline policy, PowerShell scripts, and the Pester suite. The packaging tests assemble a fixture ZIP with synthetic dependencies. Stage approved digests and archive hashes for the [API Gateway](../engineering/architecture.md#api-gateway) and every [Inference Runtime](../engineering/architecture.md#inference-runtime) image in the dependency lock. Smoke-test the offline package and authenticated inference for each device mode on compatible Windows workstations before publication.

## Contents

| Document | Description |
|----------|-------------|
| [release-process.md](release-process.md) | How to create a release |
| [dependency-mirroring.md](dependency-mirroring.md) | How to mirror upstream dependencies |
| [supply-chain.md](supply-chain.md) | Supply chain security practices |
