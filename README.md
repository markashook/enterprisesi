# Enterprise Silicon Intern

EnterpriseSI is an early draft of a self-hosted AI platform for software engineering. The managed workstation deployment targets Microsoft Configuration Manager (MECM/SCCM) and runs inference and the model gateway in WSLC containers.

## Managed workstation architecture

- **Ollama** runs model inference on the internal WSLC network.
- **LiteLLM** provides the authenticated, OpenAI-compatible API on `http://127.0.0.1:4000` and routes approved model aliases to Ollama.
- **EnterpriseSI-Runtime** is the Windows management and security layer. It supervises WSLC workloads and authorizes local management requests through a Windows named pipe.
- The MECM package targets offline deployment and provides install, repair, validation, and uninstall entry points. The separate online WSL2 lab is described below.

See the [target architecture](docs/engineering/architecture.md) for the managed runtime transition and the shared capabilities planned for software engineering teams.

## Quick Start

### MECM/SCCM Deployment

See [`packaging/mecm/application-notes.md`](packaging/mecm/application-notes.md) for full setup instructions.

| Command | Script |
|---------|--------|
| Install | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json` |
| Repair | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Repair-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json` |
| Uninstall | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\Uninstall-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json` |

### Post-Install Validation

```powershell
.\scripts\Test-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
```

### WSL2 Linux Containers (Local/Lab)

For the separate online, NVIDIA GPU container deployment:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\deployments\wslc\start.ps1
```

This no-parameter launcher requests elevation, provisions Docker inside Ubuntu,
detects engine resources, and starts Ollama, LiteLLM, PostgreSQL, disposable Redis,
and Open WebUI. Writable state uses Linux-backed named volumes. For existing
Docker/Podman installations, use `deployments/wsl2/install.ps1`.

Read the [container deployment guide](deployments/wsl2/README.md) before upgrading:
existing data requires explicit migration and the original Compose project name.
This lab path provisions images and models online and uses its own local
configuration and container network. Both stacks default to host port 4000,
so start only one on that port.

## Default Endpoints

| Endpoint | Address | Access |
|----------|---------|--------|
| LiteLLM (user-facing) | `http://127.0.0.1:4000` | Requires API key |
| Ollama (managed WSLC backend) | `http://EnterpriseSI-Ollama:11434` | Internal WSLC network |

## Requirements

- Windows 10 (build 17763) or later / Windows Server 2019 or later
- x64 architecture
- Local administrator privileges for install/repair/uninstall
- No Internet access required at install time (offline-installable)

## Documentation

- **Enterprise AI program:** [use-case catalog](docs/engineering/use-case-catalog.md) · [target architecture](docs/engineering/architecture.md) · [roadmap and evaluation](docs/engineering/roadmap.md)
- **Administrators:** [`docs/admin/`](docs/admin/)
- **Users:** [`docs/user/`](docs/user/)
- **CI/CD:** [`docs/ci/`](docs/ci/)
- **Historical native-service design:** [`INTENT.md`](INTENT.md)
- **WSL2 containers:** [deployment, migration, and tuning](deployments/wsl2/README.md)
- **Security policy:** [`SECURITY.md`](SECURITY.md)

## Repository Structure

```
.
├── INTENT.md              # Design intent for maintainers
├── config/                # Configuration templates
├── scripts/               # Install, repair, uninstall, detection, validation
│   └── modules/           # Reusable PowerShell modules
├── packaging/             # Build scripts and MECM/SCCM files
├── vendor/                # Vendored upstream components (populated by CI)
├── manifest/              # Dependency lockfile, hashes, SBOM
├── docs/                  # Administrator and user documentation
├── tests/                 # Pester test scaffolding
└── .github/workflows/     # CI, package, and release workflows
```

## Security

This package does not:
- Install language models (model content is a separate package)
- Expose services to the LAN
- Allow arbitrary model pulls by default
- Commit plaintext secrets

See [`SECURITY.md`](SECURITY.md) and [`docs/admin/threat-model.md`](docs/admin/threat-model.md) for details.
