# Enterprise AI engineering roadmap and evaluation

**Status:** Proposed · Pilot owners and numeric targets are open decisions.

> Establish a centrally managed, self-hosted Enterprise AI platform that provides secure, reusable LLM capabilities across the software engineering lifecycle, enabling intelligent engineering assistance, organizational knowledge retrieval, automated quality analysis, and controlled engineering workflow automation.

Use the [use-case catalog](use-case-catalog.md) as the backlog intake and the [target architecture](architecture.md) to identify shared dependencies. The phases below describe proposed outcomes and evidence for proceeding.

## Delivery phases

Phase 1 targets WSLC for the managed workstation pilot. Use the WSL2 developer lab for early prompt and model experiments. Validate the managed package separately, including offline installation, runtime supervision, and local access controls.

| Phase | Deliverables | Evidence to proceed |
| --- | --- | --- |
| 1. Foundational inference | Configure the authenticated LiteLLM API, model selection, key management, an interactive client, usage metrics, and a versioned prompt library. Pilot coding assistance, unit tests, requirements analysis, and supplied build diagnostics. | Run an authenticated chat and verify missing credentials are rejected and approved model routing works in the managed WSLC deployment. Compare response latency, adoption, task completion, and rubric scores with pilot targets. |
| 2. Context-aware engineering | Add ingestion, embeddings, and permission-aware retrieval for approved repositories, documentation, requirements, and standards. Pilot knowledge Q&A, code review, and documentation drafting. | Measure retrieval accuracy on a reference query set, answer grounding against cited excerpts, time saved, and reviewer usefulness. Confirm that cross-team access is denied and that removed source access no longer retrieves content. |
| 3. Engineering tool integration | Add scoped GitLab, Jira, and CI connectors. Pilot read-only diagnosis and reporting first. Introduce constrained writes after verifying the approval and audit path. | Verify that read-only credentials cannot mutate source systems and reports link to the correct records. Measure build troubleshooting time, review effort, and workflow cycle time. Before enabling a write, verify authorization, explicit approval, audit records, and safe handling of retries. |
| 4. Controlled agentic engineering | Pilot narrowly scoped coding, testing, documentation, and defect-resolution agents in isolated development environments. Validate outputs before proposing changes for human review. | Measure validated task completion, automated test results, defects, and human intervention. Exercise permission boundaries, approval denial, and failed validation. Verify that consequential changes require human approval. |

Before a pilot begins, the owner should select representative tasks, record a manual baseline, name the reviewers, and agree on thresholds for quality and time savings. Record the deployment profile, model and version, prompt or workflow version, and data scope with each evaluation. Measure latency as median and p95 over comparable requests. Track adoption as active pilot users over eligible users, and task completion as accepted outcomes over attempted tasks.

## Initial pilot acceptance criteria

| Priority | Catalog IDs | Acceptance evidence |
| --- | --- | --- |
| Coding assistant | SD-01, SD-02, SD-03 | On representative snippets, a reviewer can verify the explanation against the source. Generated or refactored code passes the supplied checks and preserves behavior where requested. |
| Unit test generation | QA-01 | Draft tests execute in the existing harness, cover the requested behaviors and edge cases, and include a test that fails for a deliberately introduced benign regression. |
| Requirements analysis | RE-01, RE-02, RE-03 | A reviewer can trace each requirement to the input, identify flagged ambiguities and assumptions, and execute the acceptance criteria as checks. |
| Build failure analysis | DO-02 | Explanations point to relevant log lines, distinguish evidence from likely causes, and offer a verification step for each material hypothesis. |
| Knowledge assistant | KM-02, KM-05 | Representative answers cite accessible source locations or revisions. Restricted queries disclose no restricted content. Unsupported questions produce a clear statement of uncertainty. |
| Repository-aware review | SD-06 | Findings identify changed files or lines and cite applicable source or standards. Reviewers record actionable findings and false positives against a reference set. |
| Technical documentation | KM-01 | A maintainer verifies generated details against the source revision, including API names, parameters, examples, and linked locations. |
| GitLab workflow assistant | AG-03 | Given an authorized project, a read-only pilot links issue, merge request, and CI evidence accurately. An inaccessible project yields no project data. |

## Prioritization rubric

Score each criterion from 1 to 5, where 1 is least favorable and 5 is most favorable. For operational risk, a higher score means the outcome is easier to validate and control. Record the evidence behind each score and flag uncertain inputs for review.

| Criterion | Weight | What to assess |
| --- | --- | --- |
| Engineering value | 30% | Expected improvements in productivity, quality, or delivery. |
| Implementation feasibility | 25% | Model capability, infrastructure, and integration effort. |
| Frequency of use | 20% | How often the intended users encounter the task. |
| Data readiness | 15% | Availability, quality, and authorized access to required context. |
| Operational risk | 10% | Ability to verify outputs, limit actions, and recover from failures. |

Calculate the weighted total on a 0–100 reporting scale by summing each score divided by 5 and multiplied by its percentage weight. With the specified 1–5 inputs the attainable range is 20–100. Use totals to rank candidates. Require permitted data access, feasible validation, and an identified operational owner before admitting a use case to a pilot.

## Backlog intake template

Copy this template into the engineering backlog when a catalog entry is selected. Split shared platform or integration dependencies into linked work items.

```markdown
## [Catalog ID] Use-case title

- Intended user and user story
- Workflow, inputs, and expected outputs
- Capability tier and linked platform or integration dependencies
- Required data, source locations, classification, and access policy
- Expected benefit, baseline, metric, and target
- Acceptance criteria and evaluation dataset or fixtures
- Allowed actions, review or approval path, and failure handling
- Operational owner and review cadence
- Prioritization scores, weighted total, and supporting evidence
```
