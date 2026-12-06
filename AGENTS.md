# EnterpriseSI repository instructions

## Working in this repository

- Read Git status and the relevant source before editing. Preserve existing changes and staging. Keep changes scoped to the task and resolve conflicting edits with the user.
- Trace behavior through the normal entry points, callers, configuration, and tests. Reuse existing implementation. Preserve PowerShell 5.1 compatibility, argument quoting, and native-command exit handling.
- Treat implementation and test evidence as authoritative for current behavior. Surface discrepancies with documentation and resolve them within the task. Keep operating procedures in the [administrator guide](docs/admin/README.md) and release guidance in the [release guide](docs/ci/release-process.md).

## Managed MECM/WSLC contract

- Windows hosts the [`EnterpriseSI-Manager`](./docs/engineering/architecture.md#manager-service) management service, service identity, permissions, and firewall policy. The [Inference Runtime](./docs/engineering/architecture.md#inference-runtime) and [API Gateway](./docs/engineering/architecture.md#api-gateway) run in WSLC containers. Keep install, repair, uninstall, detection, and validation consistent across [scripts](scripts/) and [MECM packaging](packaging/mecm/).
- Publish the authenticated [API Gateway](./docs/engineering/architecture.md#api-gateway) only on host loopback at the port configured by `ApiGatewayEndpoint`. The default is `127.0.0.1:4000`. Keep the [Inference Runtime](./docs/engineering/architecture.md#inference-runtime) on the internal WSLC network and route only approved model aliases. Install and repair consume the same [shared settings](config/api-gateway.shared.yaml) for the [API Gateway](./docs/engineering/architecture.md#api-gateway).
- Use the bundled WSL installer and local Windows feature content. Preserve restart handling and default ProgramData and distro retention. Model files are delivered separately through the [offline model policy](docs/admin/model-policy.md).
- Keep the [architecture](docs/engineering/architecture.md) and affected operating instructions aligned when changing these contracts.

## Operational boundaries

- Source changes and isolated checks can proceed within task scope. System installation, elevation, Windows feature changes, service restarts, image or model downloads, and live deployments need task-specific authorization.
- Before changing data retention, permissions, network exposure, or publishing a release, confirm the target, impact, and recovery plan. For migration, preserve backups, verify source and destination, and stop concurrent writers. Avoid overwriting populated destinations and verify partial failures before retrying.
- Keep secrets and private source out of external services, commits, logs, and examples. Use synthetic credentials in tests. Skip local environment files, token-bearing configuration, runtime databases, downloaded models, and caches during ordinary inspection. Use the [private reporting procedure](SECURITY.md) for vulnerabilities.

## Verification

- Use the smallest check that exercises the changed behavior. Inspect PowerShell parser errors explicitly. For Pester, use version 5 or newer and require a nonzero test count with no failures. Use the [CI workflow](.github/workflows/ci.yml) and [Pester suites](tests/Pester/) for the current checks.
- For documentation changes, verify relative links, command paths, and whitespace. Check new files as well as the tracked diff.
- For managed lifecycle changes, verify permissions, named-pipe authorization, loopback bindings, API-key enforcement, authenticated inference, and retention on an authorized isolated Windows target as applicable. Report the evidence level and interpret PASS, WARN, FAIL, and SKIP alongside the process exit code.

## Release and handoff

- Keep release tag and version consistent. Require approved image digests, verified artifact hashes, and the expected package contents. Review SBOM coverage and smoke-test the offline package on a compatible isolated workstation before publication. Follow the [supply-chain guide](docs/ci/supply-chain.md).
- Report what changed, the checks actually run, and any remaining blocker or validation limit. Get explicit authorization before committing or publishing.
