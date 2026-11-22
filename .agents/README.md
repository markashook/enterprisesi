# EnterpriseSI agent protocol

## Purpose and activation

This folder defines a rigorous, risk-based operating protocol for agents working
in this repository. Start at the root [AGENTS.md](../AGENTS.md). It directs agents
to load these documents as needed; files in this folder are not enforcement
hooks, custom-agent definitions, or skills.

Do not require approval for every edit or harmless validation. Require informed
authorization where actions affect installed software, operational data, trust
boundaries, or published artifacts.

## Routing table

| Work | Read |
|------|------|
| Any implementation or investigation | [Workflow](workflow.md) |
| Choosing components or tracing cross-surface behavior | [Architecture](architecture.md) |
| Host changes, credentials, migration, deployment, or release | [Safety](safety.md) |
| Tests, builds, acceptance evidence, or CI changes | [Validation](validation.md) |
| Assessing repository maturity or protocol assumptions | [Evaluation](evaluation.md) |

## Protocol authority and maintenance

- These are repository conventions, not a replacement for user authorization or
  the agent host's instruction precedence and tool restrictions.
- Load only applicable sections. Do not copy the entire folder into every task.
- Follow explicit task scope. A review request is not permission to deploy,
  migrate data, or implement unrelated fixes.
- Update the corresponding protocol when an architectural contract, command,
  safety gate, or test prerequisite changes.
- Keep operational instructions in existing product documentation; link to them
  instead of maintaining competing installation guides here.
- Do not add speculative roles, mandatory delegation, shell hooks, external
  integrations, or tool permissions without a concrete requirement.

## Completion standard

Changes are complete when they are saved, the requested outcome is covered by
appropriate evidence, related documentation is aligned, and remaining limitations
are explicit. A commit is not required unless requested. A passing mocked suite
does not waive target-host integration checks.
