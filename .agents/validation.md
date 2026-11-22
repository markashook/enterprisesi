# Validation and evidence protocol

## Choose the smallest sufficient level

| Level | Evidence | Does not establish |
|-------|----------|--------------------|
| Static | Parser, YAML/JSON parsing, link checks, diff checks, Compose rendering | Installation, application readiness, GPU use |
| Isolated behavioral | Unit tests, fake engine, temporary provisioning/migration fixtures | Real engine semantics, host ACL/firewall behavior |
| Target integration | Authorized real-engine startup, authenticated chat, GPU inspection, Windows lifecycle tests | Production release integrity or all supported hosts |
| Release acceptance | Verified dependencies, package/version/SBOM/checksums, isolated install/repair/uninstall | Guarantees beyond tested targets and scenarios |

Report the level actually reached. Escalate based on the change, not habit.
Read the current [CI workflow](../.github/workflows/ci.yml) for authoritative
selectors, prerequisites, and version expectations.

## PowerShell syntax

Parse the affected `.ps1`/`.psm1` files and inspect the returned parser errors.
`ParseFile` returning an AST is not sufficient, because syntax errors can be
returned separately instead of thrown:

```powershell
$tokens = $null
$parseErrors = $null
$null = [System.Management.Automation.Language.Parser]::ParseFile(
    (Resolve-Path '.\deployments\wslc\start.ps1').Path,
    [ref]$tokens,
    [ref]$parseErrors
)
if ($parseErrors.Count -gt 0) {
    $parseErrors | ForEach-Object { Write-Error $_ }
    throw 'PowerShell syntax validation failed.'
}
```

Use the affected path rather than recursively scanning runtime state. If an
existing PSScriptAnalyzer installation is available, use the CI severity and
rule configuration on the affected source.

## Pester

CI expects Pester 5 or newer. For a focused WSL helper change:

```powershell
Import-Module Pester -MinimumVersion 5.0
$result = Invoke-Pester -Path .\tests\Pester\WslDeployment.Tests.ps1 -PassThru
if ($result.FailedCount -gt 0 -or $result.TotalCount -eq 0) {
    throw 'Targeted deployment tests failed or no tests ran.'
}
```

Choose the corresponding files under [Pester tests](../tests/Pester/) for native
changes. Run the full suite when shared behavior warrants it. A missing or
incompatible Pester version is a prerequisite failure, not a passing test;
do not assume the Windows-bundled version meets CI requirements.

## Compose and shell behavior without deployment

```powershell
python -B -m unittest discover -s tests -p test_wsl_deployment.py -v
if ($LASTEXITCODE -ne 0) {
    throw 'Container configuration or shell behavior tests failed.'
}
```

The [test suite](../tests/test_wsl_deployment.py) requires Python, a Compose CLI,
and Bash. It renders Docker/Podman configurations using synthetic credentials
and exercises provisioning/migration using temporary fixtures and a fake Ollama.
It does not start the production stack or download real models.

- Validate the Podman override through Compose, not just a generic YAML parser:
  `!reset` is a Compose-specific tag.
- Validate shell syntax and embedded WSL shell blocks when changed.
- Test failure behavior, existing credential preservation, minimum resources,
  empty/invalid/duplicate model lists, failed downloads, atomic config output,
  migration refusal/retry, and stopped-writer ordering as applicable.
- Inspect tests if they change; make sure a passing assertion measures the
  requirement rather than merely matching a string in source.

Do not use `start.ps1`, `install.ps1`, `up`, migration, or package-build commands
as substitutes for read-only checks. Even a configuration-only helper can read a
live engine and write an environment file; use isolated files and the
[safety gate](safety.md).

## Target integration: only when authorized

For WSL containers, verify the selected GPU mechanism, health, published host
bindings, generated aliases, unauthenticated rejection, authenticated model
listing, a chat through LiteLLM/WebUI, and GPU processor assignment during an
actual inference. Preserve existing data and inspect logs on failures.

For native Windows lifecycle changes, use an isolated compatible Windows target
to verify service identity, configuration, ACLs, firewall ownership, loopback
bindings, API-key enforcement, model policy, repair, and uninstall retention.
Interpret `PASS`, `WARN`, `FAIL`, and `SKIP` and process exit codes together.
Do not turn documented loopback-firewall uncertainty into a false pass.

Use the operational commands in the [administrator guide](../docs/admin/README.md)
or [container guide](../deployments/wsl2/README.md), not unreviewed ad hoc recipes.

## Documentation-only changes

No runtime tests are needed unless documentation tests exist or examples change
executable behavior. Check:

- New relative links resolve.
- Commands match the current source and identify shell/working directory.
- Native and container policy claims remain explicitly scoped.
- No secrets, unverified release claims, or unsupported automatic-discovery
  promises were introduced.
- `git diff --check` passes; review untracked deliverables separately because
  ordinary Git diffs do not include their content.
