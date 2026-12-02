# Enterprise Silicon Intern

EnterpriseSI runs language models locally on Windows workstations. Developers can connect an editor or chat client to ask questions about code, draft tests, or explain build errors.

## Choose a deployment

| Goal | Start here |
| --- | --- |
| Deploy to managed workstations | Use the [managed WSLC package](docs/admin/README.md). Microsoft Configuration Manager (MECM) distributes the offline package. |
| Connect a client to an existing installation | Use the [client setup guide](docs/user/README.md). You need the gateway URL, an API key, and an available model name. |

## How it works

1. A client sends your request to the **API gateway** at http://127.0.0.1:4000/v1 on your workstation. The gateway checks your API key and chooses the model you requested.
2. The **model runtime** runs the model and sends its response back through the gateway. The runtime stays inside the container network.
3. In the managed package, **EnterpriseSI-Manager** is the Windows service that supervises the containers. It uses **WSLC**, the container runtime supplied with the Windows Subsystem for Linux.

The managed package is in development. Use a managed WSLC installation to validate offline packaging, Windows permissions, and the management service.

## Repository guide

| Location | Contents |
| --- | --- |
| [Managed scripts](scripts/) and [runtime broker](runtime-broker/) | Windows installation, repair, and container management |
| [Shared and managed configuration](config/) | Gateway settings, approved models, and managed package policy |
| [Packaging workflow](docs/ci/release-process.md) | How to build and verify the offline package |
| [Engineering program](docs/engineering/use-case-catalog.md) | Use cases, [target architecture](docs/engineering/architecture.md), and [roadmap](docs/engineering/roadmap.md) |

See the [security policy](SECURITY.md) for the managed deployment's trust boundaries.
