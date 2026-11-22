# EnterpriseSI agent entry point

Use this entry point for repository work. Read the
[protocol index](.agents/README.md), then load only the protocol sections relevant
to the task. The `.agents/` documents are linked operating guidance, not executable
hooks or automatically discovered custom agents.

## Non-negotiable project boundaries

- Distinguish the **native Windows/MECM package** from the **online WSL2 lab
  stack**. Do not transfer security, installation, or lifecycle guarantees
  between them. See [architecture](.agents/architecture.md).
- Inspect the current files and Git status before editing. The worktree can
  contain valuable uncommitted and untracked implementation. Preserve it.
- Keep user-facing host listeners loopback-only. Route inference through
  authenticated LiteLLM; do not publish the container Ollama backend.
- Never commit credentials or inspect runtime databases, caches, model blobs,
  `.env` files, or virtual environments merely to understand the code.
- Treat installs, elevation, daemon restarts, model downloads, migrations,
  release publication, and destructive operations as operational actions,
  not ordinary tests. Follow [safety gates](.agents/safety.md).

## Delivery contract

1. Establish the affected deployment path, current behavior, and measurable
   acceptance criteria.
2. Follow [the change workflow](.agents/workflow.md); implement complete,
   focused changes using existing conventions.
3. Run the smallest relevant checks from [validation](.agents/validation.md).
   A parser check, mock, or Compose render is not a working deployment.
4. Update directly affected documentation. Keep Windows-package and container
   instructions explicitly scoped.
5. Report what changed, checks actually run, remaining risks, and operational
   actions not performed. Do not imply a release or GPU deployment was verified
   without that evidence.

Repository documentation and implementation are the evidence for technical
claims; protocol documents do not replace them. If they disagree, identify the
discrepancy and resolve it within the task rather than silently assuming either
is correct.
