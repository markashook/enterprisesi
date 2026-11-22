# Repository evaluation supporting this protocol

## Scope and date

Evaluated the current working tree on 2026-10-23 for agent-operating guidance.
This is an architecture/workflow assessment, not a vulnerability audit, release
certification, or successful target-host deployment.

The working tree included substantial modified documentation and untracked
container implementation/tests. Those are relevant source, not disposable
scratch work. Runtime data and credentials were excluded from inspection.

## Evidence and consequences

| Observation | Source | Protocol consequence |
|-------------|--------|----------------------|
| Native Windows services and WSL2 containers have different installation/security models | [Overview](../README.md), [intent](../INTENT.md), [container guide](../deployments/wsl2/README.md) | Choose the deployment path before changing policy or lifecycle |
| Native lifecycle behavior is spread across scripts and reusable modules | [Scripts](../scripts/), [modules](../scripts/modules/) | Trace install/repair/validation/uninstall impacts together |
| Package assembly stages native package content, not automatically the container deployment | [Build-Package](../packaging/Build-Package.ps1) | Do not imply native releases distribute or inventory container images |
| WSL data can predate named-volume changes | [Shared deployment helper](../deployments/wsl2/deployment.ps1), [migration script](../deployments/wsl2/migrate-data.sh) | Require explicit migration and preserve project/database identity |
| Docker GPU reservations and Podman CDI differ | [Compose](../deployments/wsl2/docker-compose.yml), [Podman override](../deployments/wsl2/docker-compose.podman.yml) | Validate the actual selected mechanism |
| Provisioning and runtime share model state but use different network boundaries | [Provisioning](../deployments/wsl2/provision-models.sh), [Compose](../deployments/wsl2/docker-compose.yml) | Preserve stopped-writer ordering and isolated runtime |
| Tests cover configuration/mocked behavior; host behavior needs additional evidence | [Python tests](../tests/test_wsl_deployment.py), [Pester tests](../tests/Pester/), [CI](../.github/workflows/ci.yml) | Separate static, isolated, and target integration claims |
| Dependency metadata still contains placeholders | [Dependency lock](../manifest/dependencies.lock.json) | Treat release readiness as blocked until real values and verification exist |
| Vendor content is scaffolded and SBOM tooling is documented as a stub | [Vendor guide](../vendor/README.md), [supply-chain guide](../docs/ci/supply-chain.md) | Do not claim offline production artifacts or complete inventory from repository presence alone |

## Strengths

- Clear native lifecycle entry points and modular implementation.
- Documented loopback, authentication, data-retention, and firewall limitations.
- Container configuration separates model provisioning from runtime inference.
- Existing validation tooling can support focused changes without installing the
  stack on the current workstation.
- Deployment documentation explicitly describes migration and runtime scope.

## Remaining validation boundaries

- A current lockfile/vendor/SBOM scaffold is not a validated release.
- Compose rendering and fixture tests do not prove a working GPU chat or
  migration on every engine/host combination.
- Windows service creation, ACL/account behavior, and firewall effects need an
  appropriate isolated target.
- Prior reported test results are historical evidence only. Rerun relevant tests
  for new implementation changes.

## Protocol design

The root entry point is intentionally short. Detailed documents separate
architecture, workflow, safety, and validation so agents can load only applicable
guidance. No executable enforcement, additional agents, dependency installation,
or machine reconfiguration is introduced by this folder.

Revisit this evaluation when repository structure, deployment scope, release
maturity, or validation capabilities change. Treat observations above as a dated
assessment, not permanent assertions that the project must remain scaffolded.
