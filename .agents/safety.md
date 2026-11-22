# Risk and operational safety gates

## Authorization model

| Level | Examples | Required behavior |
|-------|----------|-------------------|
| Source-only | Read source, edit requested implementation/docs, parse files, isolated unit tests, Compose rendering with synthetic credentials | Proceed within scope; preserve worktree and avoid operational state |
| Local operational | UAC, install/repair/uninstall, enable Windows features, update WSL, restart Docker/services, launch containers, pull models/images, create runtime credentials | Require task-specific authorization with target and side effects understood; stop if not authorized |
| Data/trust/publication | Volume migration or removal, database credential rotation, external network exposure, changing ACL/account policy, release publication, destructive cleanup | Confirm target, impact, backups/recovery, and acceptance criteria before execution |

An explicit deployment request can authorize its stated operations; do not demand
redundant approval for each already authorized step. Conversely, a code-change
request alone does not authorize installing or restarting the current host.

## Worktree and filesystem

- Never revert, stage, commit, or delete someone else's changes incidentally.
- Stop and ask if unexpected changes conflict with the requested edit.
- Do not delete roots, whole workspaces, runtime data trees, or unknown volumes
  as cleanup. Resolve and inspect exact targets first.
- Only remove temporary files created for the task. Prefer isolated temporary
  paths and clean them up without affecting concurrent work.
- Do not terminate processes by image/name. Use only known task-owned process
  identifiers and stop helpers when finished.

## Secrets and external systems

- Do not read or print `.env`, gateway keys, passwords, databases, or token-bearing
  configuration for ordinary evaluation. Ask for redacted diagnostics when needed.
- Validate with synthetic credentials; never embed real secrets in tests,
  command examples, logs, artifacts, or commits.
- Do not generate replacement credentials for an existing database when its
  matching environment file is missing. Restore or explicitly rotate them.
- Changing a PostgreSQL environment variable does not rotate its SQL role
  password. Treat rotation as a coordinated database operation.
- Do not send private source/configuration to external services. Public upstream
  documentation or public image metadata can be consulted without uploading
  repository contents.
- Follow [security reporting](../SECURITY.md) for vulnerability disclosures.

## Container and WSL operations

- Identify engine, Windows account, WSL distribution, Compose project, source
  directories, destination volumes, and writers before migration.
- Back up state before migration or upgrade. Never use `down --volumes` as a
  generic restart, troubleshooting, or migration command.
- Keep the original project/database volume name. A new empty volume is not
  evidence that old state has been migrated.
- Refuse nonempty destination overwrites. Do not treat a partial copy as success
  or delete its contents automatically to force a retry.
- Confirm that required migration scripts/paths resolve in the engine's host
  context, particularly for remote Podman machines.
- Before provisioning, stop inference writers sharing the model volume.
- Do not restart unrelated workloads to make a test pass.
- UAC cancellation, different-account elevation, engine failures, failed pulls,
  and readiness failures must remain explicit failures.

## Release operations

Before producing or publishing a production release:

1. Verify version/tag consistency and inspect the applicable dependency lock.
2. Reject placeholders, missing vendor content, and checksum mismatches.
3. Verify dependencies and generated artifact checksums using existing tooling.
4. Check the actual SBOM quality and scope; a generated stub is not a complete
   production supply-chain inventory.
5. Validate the package on an appropriate isolated target; source tests alone
   cannot establish service installation, ACL, firewall, or upgrade correctness.
6. Obtain publication authorization and inspect intended artifacts.

Do not disable integrity gates, fabricate hashes, silently substitute versions,
or describe a scaffold artifact as production-ready.
