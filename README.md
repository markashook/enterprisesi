# Enterprise Silicon Intern

EnterpriseSI helps teams operating in a managed Microsoft Windows environment deploy inference infrastructure locally on users' workstations. The target users of these capabilities are technical management and engineering staff that regularly interact with complex systems whose productivity can be increased through the use of language model inferrence to include use of chat clients or other agent applications to ask questions about computer code and/or design specifications; draft requirement text and/or test plans; assist in troubleshooting activities; or other use cases (refer to the [use case catalog](./docs/engineering/use-case-catalog.md) for targeted applications).

## Getting Started

| Persona | Goal | Start here |
| --- | --- | --- |
| Administrator | Deploy to managed workstations | Use the [managed package](docs/admin/README.md) manually or thorugh Microsoft Configuration Manager (MECM) for offline distribution. |
| User | Connect a client/agent to an existing installation | Use the [client setup guide](docs/user/README.md). You need the [API Gateway](./docs/engineering/architecture.md#api-gateway) URL, an API key, and an available model name. |

## How it works

1. An Administrator installs the baseline package and at least one set of model weights.
  * NOTE: A User may command installation using tooling like Microsoft Endpoint Configuration Manager, but the installation scripts require Administrator rights.
2. An Administrator configures and applies security policies of their choosing.
3. The installed **[`EnterpriseSI-Manager`](./docs/engineering/architecture.md#manager-service)** service starts/stops/monitors the other components, ensuring they are operational and conform to the configured policies.
   * NOTE: The [Manager Service](./docs/engineering/architecture.md#manager-service) manages the lifecycle of the other components within the container runtime supplied with the Windows Subsystem for Linux (WSLC).
4. A User opens the **[API Gateway](./docs/engineering/architecture.md#api-gateway)** from a browser on the local workstation, generates a local API key, and saves the key for later use.
   * NOTE: The key authenticates the user to the [API Gateway](./docs/engineering/architecture.md#api-gateway).
5. A User with an active API key connects a chat (or other agent) application to the OpenAI-compatible endpoint of the **[API Gateway](./docs/engineering/architecture.md#api-gateway)** from the local workstation.
   * NOTE: The endpoint is not available to remote sytems and all connections enforce separation between API keys to prevent context spillage between users sharing the system.
6. The **[API Gateway](./docs/engineering/architecture.md#api-gateway)** securely routes session data between the **[Inference Runtime](./docs/engineering/architecture.md#inference-runtime)** and user applications, monitoring for--and reporting--policy violations according to Administrator-controlled policies.
   * NOTE: The **[Inference Runtime](./docs/engineering/architecture.md#inference-runtime)** is not directly available to users, as its endpoint can only be accessed from within an on-workstation, fully-isolated, container network.

## Repository guide

| Location | Contents |
| --- | --- |
| [Github information](.github/) | Text templates to simplify repository management |
| [CI/CD workflows](.github/workflows/) | GitHub Actions workflows for continuous integration and delivery |
| [Shared and managed configuration](config/) | Baseline [API Gateway](./docs/engineering/architecture.md#api-gateway) settings, approved models, and managed package policies |
| [Documentation](docs/) | General documentation for the project, including architecture, use cases, and roadmap |
| [Administrator Guide](docs/admin/) | Instructions and best practices for administrators managing the system |
| [Continuous Integration](docs/ci/) | Instructions for building and verifying the offline packages |
| [System Engineering](docs/engineering/) | Describes the target [system architecture](docs/engineering/architecture.md), [use cases](docs/engineering/use-case-catalog.md), and [development roadmap](docs/engineering/roadmap.md) |
| [User guide](docs/user/) | Instructions and best practices for users interacting with the system |
| [Third-party components](manifest/) | Information about third-party components used in the project |
| [Packaging](packaging/) | Scripts for building offline packages targeted for deployment with Microsoft Endpoint Configuration Manager |
| [Manager Service](./docs/engineering/architecture.md#manager-service) | [Source code](runtime-broker/) for the [`EnterpriseSI-Manager`](./docs/engineering/architecture.md#manager-service) component |
| [Managed scripts](scripts/) | Windows installation, repair, removal scripts for use by Microsoft Endpoint Configuration Manager |
| [Tests](tests/) | Test cases and scripts for validating the components and build system |
| [Agents](AGENTS.md) | Information for agents used to contribute to the project |
| [Contributing](CONTRIBUTING.md) | Guidelines for contributing to the project |
| [Contributors](CONTRIBUTORS.md) | List of individuals who have contributed to the project |
| [License](LICENSE) | Information about the project's licensing terms |
| [Readme](README.md) | This overview of the project and its structure |
| [Security policy](SECURITY.md) | Information about the managed deployment's trust boundaries and security practices |
