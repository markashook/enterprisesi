# Security Policy

## Supported Versions

Pursuant to the terms of the [LICENSE](/LICENSE) file, "support" is limited to answering questions and considering feature/bug requests at the leisure of the [contributors](/CONTRIBUTORS.md) of this repository and possibly that of the third-party components it incorporates into the packages it builds. Periodic Continuous Integration (CI) jobs are used to monitor the security posture of the arifacts it produces. Users of this material are authorized to use, fork, and modify as they desire pursuant to the terms of the [LICENSE](/LICENSE) file if they wish to provide their downstream users a different level of support. 

| Version | Supported          |
| ------- | ------------------ |
| 1.0.x   | :white_check_mark: |

## Reporting a Vulnerability

To report a security vulnerability exposed by the EnterpriseSI components, please do **not** open a public GitHub issue.

Instead, contact the repository maintainers privately through the GitHub Security Advisory feature:
1. Go to the repository **Security** tab.
2. Select **Report a vulnerability**.
3. Provide a clear description, reproduction steps, and impact assessment.

We aim to acknowledge reports within 5 business days and provide a resolution timeline within 30 business days depending on severity.

## Managed deployment security

Run the managed WSLC package on patched enterprise workstations with trusted local administrators. The [API Gateway](./docs/engineering/architecture.md#api-gateway) exposes an authenticated loopback endpoint on the configured port (default: http://127.0.0.1:4000). The [Inference Runtime](./docs/engineering/architecture.md#inference-runtime) is only accessible on the internal WSLC network created for it. [`EnterpriseSI-Manager`](./docs/engineering/architecture.md#manager-service) provides Windows-side runtime management. Protect the [API Gateway](./docs/engineering/architecture.md#api-gateway) key and offline model content using the configured Windows file system Access Control Lists (ACL).

Refer to [managed threat model](docs/admin/threat-model.md) for more information like target-host checks.
