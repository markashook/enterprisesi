# WSL2 container deployment

This is an **online, single-user local/lab deployment**, separate from the
offline MECM Windows-service package. It runs Ollama, LiteLLM, PostgreSQL,
Redis, and Open WebUI as Linux containers. Docker Engine inside WSL Ubuntu is
the default; Docker Desktop with WSL integration and Podman are alternatives.
Do not run a second Docker daemon inside a Docker Desktop-integrated distro.

## Requirements

- Windows 10 build 19044 or newer (Windows 11 recommended), current WSL2,
  and Ubuntu 22.04 or later for the provisioning launcher.
- Firmware virtualization and a Windows NVIDIA driver supporting CUDA on WSL.
  Do not install a Linux NVIDIA display driver inside WSL.
- Linux x64 containers. Image references are release-tagged and pinned to
  verified Linux/amd64 manifest digests, not floating `latest`/`main` tags.
- At least 8 GiB RAM and 2 CPUs available **to the container engine**; 16 GiB or
  more is recommended for the default 8B model. Sufficient GPU VRAM and disk
  space are required. Actual needs depend on model, context, and GPU offloading.
- A modern Docker Compose provider supporting health-based dependencies,
  `service_completed_successfully`, and `up --wait`. Podman must use a provider
  supporting the `!reset` override tag (Docker Compose 2.24.4+ or compatible).
- Internet access for packages, images, and missing models during provisioning.

## Start from Windows: Docker Engine inside WSL

From the repository root:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\deployments\wslc\start.ps1
```

No parameters are required. The launcher:

1. Requests UAC elevation for WSL setup and forwards supplied parameters.
   Elevation must use the same Windows account because WSL distros are per-user.
2. Enables/updates WSL prerequisites, sets defaults, and installs Ubuntu if absent.
   If a reboot is required, restart Windows and rerun.
3. Installs Docker Engine, Compose, and NVIDIA Container Toolkit inside Ubuntu,
   configures the NVIDIA runtime, and verifies GPU access in a container.
   An already configured runtime is reused without reinstalling packages or
   restarting its daemon. Initial runtime configuration restarts Docker and can
   interrupt other containers in that Ubuntu engine.
4. Detects engine-visible RAM/CPU capacity, creates `.env` with random credentials
   if absent, and fills missing resource limits without replacing existing values.
5. Validates the Compose model, checks for legacy data, stops this project's
   inference services, provisions missing models, and waits for service health.

Optional parameters: `-Distribution Ubuntu`, `-ProjectName enterprisesi`,
`-EnvFile <path>`, `-ComposeFile <path>`, and `-MigrateLegacyData`.
Alternate manifests must retain the deployment's services, volume keys, and
relative provisioning files; this is not a generic Compose launcher.
Relative file arguments are resolved before elevation.

Rerunning intentionally restarts inference and WebUI so the provisioning server
and inference server never write the same model volume concurrently. PostgreSQL
and Redis need not restart. The health wait is 30 minutes; large first-time model
downloads may take longer. On failure, inspect logs and rerun; completed models
are reused, and failed pulls/configuration never count as a successful deployment.

## Existing Docker or Podman installation

The lightweight helper does not install a runtime or request elevation:

```powershell
.\deployments\wsl2\install.ps1 -Runtime Docker
# Or, after configuring Podman CDI:
.\deployments\wsl2\install.ps1 -Runtime Podman
```

`Auto` selects Docker if its CLI exists, otherwise Podman. An unavailable engine
is an error, not a reason to silently switch data stores. `-SkipCompose` prepares
and validates configuration without starting or stopping services; it still
requires a running engine for sizing. `-ProjectName`, `-EnvFile`, and
`-MigrateLegacyData` are also supported.

### Podman GPU override

Generate the CDI spec **inside the Podman engine VM**, not a client Ubuntu distro:

```powershell
podman machine ssh
# Inside the VM, with NVIDIA Container Toolkit already installed:
sudo nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml
nvidia-ctk cdi list
exit
```

The list must contain `nvidia.com/gpu=all`. The helper combines
`docker-compose.yml` with `docker-compose.podman.yml`. The override removes
Docker's NVIDIA reservation and requests the CDI device instead. Do not mount
`/usr/lib/wsl/lib` or `/dev/dxg` from a client distro into the engine VM.
Docker uses its NVIDIA device reservation and does not need this override.

## Manual Compose operation

Prefer a helper for initial setup and sizing. For manual setup, copy
`enterprisesi-wsl2.env.example` to `.env` and set both credentials:

- `LITELLM_MASTER_KEY`: a unique key starting with `sk-`.
- `LITELLM_DATABASE_PASSWORD`: at least 16 URL-safe characters:
  letters, digits, `.`, `_`, `~`, `-`.

Empty secrets fail Compose interpolation. The helpers also reject old placeholder
values and invalid database-password characters. Existing `.env` credentials
are never silently changed. If a known database volume exists but `.env` is
missing, helpers require its matching credentials instead of generating new ones.
For an existing database, changing `.env` alone
does **not** rotate the PostgreSQL role password; rotate it in PostgreSQL first.
Protect `.env` with appropriate filesystem permissions. It and migration markers
are ignored by Git; custom environment-file paths must also be kept out of Git.

From this directory in WSL (replace `docker compose` with `docker-compose` if
using a standalone provider):

```bash
docker compose --env-file .env config --quiet
# Required before rerunning provisioning against an existing stack:
docker compose --env-file .env stop open-webui litellm ollama model-init
docker compose --env-file .env up -d --wait --wait-timeout 1800
docker compose --env-file .env ps
```

For Podman, use both manifests for **every** Compose operation:

```bash
podman compose --env-file .env -f docker-compose.yml -f docker-compose.podman.yml up -d --wait --wait-timeout 1800
```

Retain `--project-name <name>` on every manual command if you selected a
non-default project. Container names are generated by Compose, allowing separate
projects, but host ports 3000/4000 still conflict if both are started unchanged.

## Models, configuration, and network boundaries

`OLLAMA_MODELS_TO_PULL` is a pipe-delimited list, defaulting to
`granite3.1-dense:8b-instruct-q4_K_M`. Model names are validated before use.
The one-shot `model-init` container:

- Starts its own CPU-only Ollama server on its container loopback.
- Uses a separate outbound-capable provisioning network with no published ports.
- Pulls missing listed models into `ollama-data`; existing models are reused.
- If `ENTERPRISEAI_OFFLINE=true` is set in the environment file, fails
  instead of pulling any missing model. This setting does not install images,
  WSL, or model content and does not by itself make the lab stack offline.
- Generates LiteLLM aliases `local/<model-name>` with the explicit
  `ollama_chat/` provider and `http://ollama:11434`.
- Appends settings from `data/litellm/config.yaml.txt` and publishes the config
  atomically into the `litellm-config` volume only after successful provisioning.

Change the model list or settings template, then rerun a helper. Removing a model
from the list removes its gateway alias but does not delete downloaded content.
Model tags themselves are not immutable; existing downloads are not automatically
refreshed on every start. Manage model updates deliberately.

Runtime Ollama, PostgreSQL, and Redis use the internal `model-net`. Ollama has
no published host port or normal outbound route. LiteLLM joins both `model-net`
and `edge-net`; WebUI joins `edge-net`. These networks are not per-service
firewalls: gateway containers and engine administrators remain trusted.
This lab provisioning mechanism does not implement the Windows package's
approved-registry, service-account, ACL, or offline-install policy.

PostgreSQL, Redis, Ollama, LiteLLM, and WebUI have readiness checks. Gateway
startup waits for successful provisioning and healthy dependencies; WebUI waits
for the gateway. Readiness is not proof of successful GPU inference: test a chat.

## Storage and migration

Writable state uses Linux-backed engine-managed volumes:

| Volume key | Contents |
|------------|----------|
| `ollama-data` | Models and Ollama state |
| `open-webui-data` | WebUI database, uploads, caches |
| `litellm-config` | Generated gateway configuration |
| `litellm-postgres-data` | PostgreSQL data |

Names are project-prefixed, for example `enterprisesi_ollama-data`. Redis is a
disposable, memory-bounded LRU response cache: no AOF, snapshots, or persistent
volume. An old `litellm-redis-data` volume is left untouched but no longer used.
Only small read-only scripts/settings are bind-mounted from the checkout.
This avoids Windows/WSL filesystem overhead on model and WebUI data.

**Before upgrading an existing deployment:**

1. Back up `.env`, PostgreSQL, and the old `data/ollama` and `data/open-webui`.
2. Stop the old stack using its original manifest/project/runtime. Do not use
   `down --volumes`; that deletes persistent state.
3. Keep the original Compose project name. Older direct Compose/helper runs
   often used `wsl2`; the WSL provisioning launcher used `enterprisesi`.
   The helper refuses a known old database volume if it would select a new one.
   Other custom project names must be retained explicitly.
4. Correct old placeholder credentials. For an existing PostgreSQL volume,
   coordinate the SQL role-password rotation with the `.env` update.
5. Run the matching helper with migration explicitly enabled, for example:

```powershell
.\deployments\wsl2\install.ps1 -Runtime Podman -ProjectName wsl2 -MigrateLegacyData
# Or, for the Docker-in-Ubuntu deployment:
.\deployments\wslc\start.ps1 -ProjectName enterprisesi -MigrateLegacyData
```

Migration requires all old/new project writers to be stopped, mounts source
directories read-only, and copies into empty named volumes without network
access. It refuses to overwrite existing destination data. Successful per-volume
markers allow a completed copy to be reused on retry; a partial unmarked copy
requires inspection/backup and manual recovery before retrying. Source directories
and existing PostgreSQL/Redis volumes are never deleted. An environment-adjacent
migration marker allows later runs to keep the source directories as backups.
Changing engines or hosts is a separate export/import operation, not an
automatic migration.

After migrating WebUI, persisted connection settings can override environment
values. In **Admin Panel > Connections**, enable OpenAI, use
`http://litellm:4000/v1`, and set the current gateway key. Do not globally disable
persistent configuration unless discarding UI-managed settings is intentional.

## Resource tuning

Helpers inspect the selected engine's available RAM and CPUs, not Windows host
totals. They budget at most 75% of engine RAM across steady-state service limits:
60% of that budget for Ollama, 15% for LiteLLM, 12% for WebUI, 10% for PostgreSQL,
and up to 3% (capped at 256 MiB) for Redis. Redis's own cache ceiling is half its
container memory limit. Provisioning has a separate 1 GiB limit and runs before
inference. CPU ceilings are engine-aware, with at most 8 for Ollama and 2 each
for LiteLLM/WebUI. CPU ceilings are shared scheduler maxima, not reserved cores.

Detected defaults are persisted once. Existing overrides are preserved. To
recalculate after a VM resize, back up `.env`, remove only the resource-limit
settings you want recalculated, and rerun a helper. All settings are listed in
the example environment file; direct Compose uses the static manifest defaults.

Inference defaults to one parallel request, one loaded model, 4096 context
tokens, and five-minute model residency. Tune `OLLAMA_*` settings to GPU VRAM,
model size, and latency requirements. RAM limits do not limit GPU VRAM. The
helpers do not guess model-specific VRAM requirements. If 8 GiB engine RAM is
insufficient for your model/offload, allocate more RAM or choose a smaller model.
Set WSL-wide memory/CPU/swap limits separately in Windows `.wslconfig`;
`autoMemoryReclaim` can help return unused Linux page-cache memory to Windows.

Every container rotates JSON logs at 10 MiB with three files. Rotation bounds
container logs, not application caches or database storage; monitor disk usage.
Update image tag **and** digest together after validation on the target runtime.
Pinning ensures reproducibility, not a guarantee that an upgrade has been
integration-tested.

## Validate, troubleshoot, and stop

Only these host endpoints are published:

- Open WebUI: http://127.0.0.1:3000
- LiteLLM API: http://127.0.0.1:4000/v1
- LiteLLM UI: http://127.0.0.1:4000/ui

Backend addresses are container-only: `ollama:11434`, `litellm-db:5432`,
`litellm-redis:6379`. Do not test Ollama at a Windows localhost port.

```bash
docker compose logs --tail=100 model-init litellm
docker compose exec ollama ollama list
# Supply your actual key locally; do not paste it into shared logs:
curl -H "Authorization: Bearer <your-key>" http://127.0.0.1:4000/v1/models
curl http://127.0.0.1:3000/health
docker compose exec ollama ollama run granite3.1-dense:8b-instruct-q4_K_M "Reply with OK."
docker compose exec ollama ollama ps
```

`PROCESSOR` should show GPU usage; partial offload may show both CPU and GPU.
Also send a chat through WebUI or `/v1/chat/completions` using
`local/granite3.1-dense:8b-instruct-q4_K_M` to verify the complete gateway path.
For GPU failures, inspect NVIDIA driver/toolkit setup and the selected runtime's
GPU configuration. For unhealthy services, inspect their logs rather than
increasing retries blindly. Provisioning failures block dependent services.

```bash
docker compose stop
docker compose down
```

Both preserve named volumes; never add `--volumes` unless intentionally deleting
state. Native Windows-service repair/uninstall/validation scripts do not manage
this container deployment. Avoid running both stacks on port 4000 simultaneously.
