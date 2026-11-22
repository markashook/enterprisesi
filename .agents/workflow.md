# Change, review, and handoff workflow

## 1. Discover without changing the machine

1. Read the request, root entry point, and relevant architecture section.
2. Inspect Git status and targeted files. Include relevant untracked source.
   Do not overwrite existing changes or read secrets to establish context.
3. Identify authoritative implementation, callers, templates, tests,
   configuration, documentation, and CI surfaces affected by the behavior.
4. Search for existing helpers and patterns before adding new logic.
5. Separate observed implementation from intended/documented behavior.
   Record contradictions relevant to the task, not a speculative general audit.

For a review, provide evidence-backed findings with affected locations, failure
conditions, and impact. Do not modify files unless implementation is requested.
Do not mistake an efficiency review for a comprehensive security assessment.

## 2. Define acceptance and risk

State the expected observable outcome, affected deployment path, and smallest
appropriate verification. Ask for a decision if reasonable choices change data
retention, network access, supported runtime, resource policy, or compatibility.

Use [safety gates](safety.md) before executing operational actions. Writing a
deployment script is not authorization to run it against the current machine.
For larger tasks, track dependencies in the session's supported planning facility;
do not create repository planning files unless requested.

## 3. Implement coherently

- Prefer a complete, simple fix over a partial workaround or new framework.
- Match local PowerShell, shell, YAML, Python, naming, and error-reporting patterns.
- Preserve PowerShell 5.1 compatibility where declared. Use Windows-compatible
  paths in PowerShell and Linux paths only where commands execute in Linux.
- Preserve parameter forwarding and native-command exit checks. Do not swallow
  exceptions, replace failed operations with success-shaped defaults, or
  disclose credentials in error messages.
- Keep shell scripts LF-compatible and validate quoting, empty input, delimiter
  cases, invalid names, and failure cleanup.
- Test recovery and reruns for provisioning/migration work. Do not start
  concurrent writers against a shared model or database volume.
- Fix tightly coupled regressions, not unrelated pre-existing defects.
- Use short clarifying comments only for non-obvious constraints.

## 4. Verify the exact requirement

Use [validation levels](validation.md). Choose tests by affected behavior, not
only file extension. Add regression coverage for the failure being fixed.

Examples:

- No-parameter launch: test defaults and elevation argument forwarding; syntax
  alone does not verify UAC behavior.
- Resource sizing: assert total memory budget, CPU ceilings, minimum-capacity
  refusal, and preservation of user overrides.
- Migration: assert nonempty-destination refusal, stopped writers, source
  retention, retry semantics, project identity, and credential continuity.
- Gateway wiring: check alias/provider/address consistency and then distinguish
  configuration evidence from a real authenticated chat.

If tools are missing, report the actual failure. Use an existing alternative
where appropriate. Do not install dependencies or start infrastructure just to
avoid declaring a validation limitation.

## 5. Align documentation

Update the operational guide first, then relevant overview, administrator,
user, CI/release, security-scope, and changelog references. Preserve their
native-package/container distinction. Verify new relative links and commands.
Do not claim automatic discovery for arbitrary `.agents/` documents; the root
entry point routes to this protocol.

## 6. Handoff

Report, proportionately to the task:

- Outcome and affected files or entry points.
- Checks actually run, their results, and important prerequisites.
- Whether tests used mocks, rendered configuration, or a live target.
- Remaining blockers, known limitations, and actions intentionally not run.
- Any migration, restart, credential, rollback, or compatibility implications.

Do not claim the full suite passed if only targeted tests ran. Do not claim
runtime verification from parser checks. Do not commit, publish, or alter
unrelated work without authorization.
