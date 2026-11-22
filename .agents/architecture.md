# Architecture and implementation contracts

## First decision: which deployment?

| Area | Native Windows package | WSL2 local/lab containers |
|------|------------------------|--------------------------|
| Entry points | `scripts/Install-EnterpriseSI.ps1`, repair/uninstall/validation scripts | `deployments/wslc/start.ps1`, `deployments/wsl2/install.ps1` |
| Runtime | Windows services, non-admin service account | Linux containers in Docker or Podman |
| Primary configuration | `config/`, rendered Windows configuration | Compose, `.env`, generated gateway configuration |
| Distribution | Vendored dependencies, offline endpoint installation | Online packages/images/model provisioning |
| State | Program Files, ProgramData, registry, service definitions | Engine-managed volumes and local environment settings |
| Policy | Approved models, API key, Windows ACL/firewall/service-account controls | Configured model aliases, gateway authentication, container network boundaries |

Primary references: [project overview](../README.md),
[design intent](../INTENT.md), [administrator index](../docs/admin/README.md),
and [container guide](../deployments/wsl2/README.md).

## Native Windows path

- Keep the lifecycle scripts and their reusable modules consistent. Trace changes
  through install, repair, detection, health, validation, and uninstall where
  relevant; do not assume updating installation alone is complete.
- Preserve loopback defaults: LiteLLM `127.0.0.1:4000`, Ollama
  `127.0.0.2:11434`. Loopback binding is not per-process authorization.
- Maintain API-key enforcement, approved-alias routing, protected configuration,
  service-account privileges, and package-owned firewall naming.
- Do not introduce endpoint-time upstream dependency downloads into the offline
  native lifecycle scripts.
- Preserve model/ProgramData retention and account-removal choices. Test
  uninstall behavior against its explicit options, not blanket deletion.
- Use existing logging and validation conventions. Read the affected script's
  exit-code contract rather than applying one numeric scheme indiscriminately.

References: [configuration](../docs/admin/configuration.md),
[model policy](../docs/admin/model-policy.md),
[firewall limitations](../docs/admin/firewall.md),
[threat model](../docs/admin/threat-model.md).

## Container path

- The default engine is Docker inside Ubuntu WSL. Podman is an alternative with
  its own engine VM and CDI override. Docker Desktop integration must not be
  confused with a separately provisioned Ubuntu Docker daemon.
- Preserve the distinction between outbound-enabled one-shot model provisioning
  and internal-only runtime Ollama. Do not solve missing-model errors by
  publishing the backend or casually granting runtime egress.
- Generated LiteLLM aliases, provider identifiers, HTTP backend addresses,
  WebUI connections, model settings, and model provisioning must agree.
- Health checks and dependency conditions express startup readiness, not
  successful chat inference or GPU offload.
- Preserve Linux-backed writable volumes, bounded disposable Redis, bounded
  logs, and single-user inference defaults unless the requested behavior changes.
- Size defaults from engine-visible resources, not Windows host totals.
  Keep existing overrides; RAM limits do not constrain GPU VRAM.
- Keep Docker NVIDIA reservations and Podman CDI separate. Verify the GPU path
  requested by the manifest, not only a different test container invocation.
- Preserve environment credentials and the original Compose project/database
  volume identity. Legacy-data migration is explicit, stopped-writer,
  non-overwriting, and source-preserving.
- WSL distributions are per-Windows-user. Elevation must preserve the account,
  argument values, path resolution, failure propagation, and no-parameter use.

Implementation is under [WSL2](../deployments/wsl2/) and
[the WSL launcher](../deployments/wslc/start.ps1). Follow the
[container migration and operation guide](../deployments/wsl2/README.md)
before operational changes.

## Packaging and release path

- Dependency locks, SHA256 verification, vendor staging, package layout,
  version metadata, and release attachments form one integrity chain.
- The native packaging path does not automatically distribute the container
  deployment or its images/models. Do not claim the native SBOM covers them.
- Keep release-tag/version consistency and dependency-integrity failures
  fail-closed; never bypass a placeholder gate to make a build appear successful.

References: [dependency mirroring](../docs/ci/dependency-mirroring.md),
[supply chain](../docs/ci/supply-chain.md),
[packaging scripts](../packaging/),
[workflows](../.github/workflows/).

## Source versus operational state

Inspect scripts, manifests, templates, tests, and documentation. Avoid broad
recursive searches through `.git`, `deployments/wsl2/venv-podman`, downloaded
models, WebUI data, PostgreSQL data, or caches. The
[LiteLLM settings template](../deployments/wsl2/data/litellm/config.yaml.txt)
is source even though it resides under `data/`; do not exclude it with a blanket
rule that hides all deployment configuration.
