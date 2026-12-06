# Managed package dependencies

The offline package stages the third-party artifacts below. Use the [dependency lock](../manifest/dependencies.lock.json) for the approved versions, image digests, and SHA256 hashes.

| Third-party software | Package use | Staged file |
| --- | --- | --- |
| [Microsoft WSL 2.9.3](https://github.com/microsoft/WSL/releases/tag/2.9.3) | x64 Windows installer for WSL and the WSLC tooling | `vendor/wsl/wsl.2.9.3.0.x64.msi` |
| [Canonical Ubuntu 24.04 LTS](https://releases.ubuntu.com/24.04/) | Root filesystem exported from the `Ubuntu-24.04` WSL distribution | `vendor/wsl/ubuntu-enterprisesi-rootfs.tar` |
| [mistral.rs 0.9.5](https://github.com/EricLBuehler/mistral.rs/releases/tag/v0.9.5), CPU | [Inference Runtime](../docs/engineering/architecture.md#inference-runtime) image for `cpu` | `vendor/wslc/inference-runtime.tar` |
| mistral.rs 0.9.5, CUDA 12.8, Ampere SM 8.6 | [Inference Runtime](../docs/engineering/architecture.md#inference-runtime) image for `cuda-ampere` | `vendor/wslc/inference-runtime-cuda-ampere.tar` |
| mistral.rs 0.9.5, CUDA 12.8, Ada SM 8.9 | [Inference Runtime](../docs/engineering/architecture.md#inference-runtime) image for `cuda-ada` | `vendor/wslc/inference-runtime-cuda-ada.tar` |
| mistral.rs 0.9.5, CUDA 12.8, workstation Blackwell SM 12.0 | [Inference Runtime](../docs/engineering/architecture.md#inference-runtime) image for `cuda-blackwell` | `vendor/wslc/inference-runtime-cuda-blackwell.tar` |
| [LiteLLM 1.106.6](https://github.com/BerriAI/litellm/releases/tag/v1.106.6) | [API Gateway](../docs/engineering/architecture.md#api-gateway) image. It supplies Python for the readiness probe. | `vendor/wslc/api-gateway.tar` |

The package also stages the source-built [`EnterpriseSI-Manager`](../docs/engineering/architecture.md#manager-service) executable at `vendor/service-wrapper/EnterpriseSI-Manager.exe`. Its Go dependencies include `github.com/Microsoft/go-winio` and `golang.org/x/sys`. [Go module manifest](../runtime-broker/go.mod)

Container images also carry upstream libraries and base-system packages. Review SBOM coverage for the staged images before publication. [Release integrity guide](../docs/ci/supply-chain.md)

Keep binary payloads out of source control and stage approved files at the paths above. [Dependency mirroring guide](../docs/ci/dependency-mirroring.md)
