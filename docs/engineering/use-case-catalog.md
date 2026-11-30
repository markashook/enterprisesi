# Enterprise AI software engineering use-case catalog

**Status:** Proposed · **Scope:** 53 use cases across 10 engineering domains

Enterprise AI would provide a centrally managed, self-hosted set of LLM capabilities that software engineering teams can reuse for implementation, quality, delivery, and knowledge access. A shared inference API, common evaluation, and consistent governance would let teams build on the same platform. See the [target architecture](architecture.md) and [roadmap and evaluation plan](roadmap.md).

## Capability tiers

| Tier | Capability | Required capability for a use case |
| --- | --- | --- |
| T1 | LLM inference | Prompting, analysis, reasoning, generation, and summarization using material supplied by the user. |
| T2 | Context-aware AI | Retrieval-augmented generation (RAG), embeddings, repository and document indexing, or organizational knowledge integration. |
| T3 | Tool-enabled AI | Access to external APIs or development tools for diagnosis, coordination, or controlled actions. |

Each row identifies the capability needed for the workflow as described. The draft runtime provides a local inference foundation for T1. T2 and T3 require platform work and integration.

## A. Requirements engineering and project planning

| ID | Use case | Tier |
| --- | --- | --- |
| RE-01 | Convert stakeholder requests into structured software requirements and user stories. | T1 |
| RE-02 | Evaluate requirements for ambiguity, completeness, consistency, and testability. | T1 |
| RE-03 | Generate acceptance criteria from requirements. | T1 |
| RE-04 | Identify conflicting or duplicate requirements across specifications. | T2 |
| RE-05 | Establish and maintain traceability between requirements, code, tests, and defects. | T3 |

Better requirements can reduce rework and improve traceability.

## B. Software architecture and system design

| ID | Use case | Tier |
| --- | --- | --- |
| AR-01 | Generate software architecture alternatives from system requirements. | T1 |
| AR-02 | Evaluate performance, scalability, reliability, and maintainability tradeoffs. | T1 |
| AR-03 | Generate interface specifications, API contracts, and data schemas. | T1 |
| AR-04 | Evaluate existing architectures against organizational design standards. | T2 |
| AR-05 | Identify architectural dependencies and potential technical debt across repositories. | T2 |

Teams can iterate on designs faster and apply standards consistently.

## C. Software development and implementation

| ID | Use case | Tier |
| --- | --- | --- |
| SD-01 | Generate source code from natural-language specifications. | T1 |
| SD-02 | Explain unfamiliar or legacy source code. | T1 |
| SD-03 | Refactor code for maintainability and readability. | T1 |
| SD-04 | Translate code between programming languages or frameworks. | T1 |
| SD-05 | Generate boilerplate, configuration files, and API clients. | T1 |
| SD-06 | Perform context-aware code review and suggest improvements. | T2 |
| SD-07 | Implement approved issues through repository-aware coding agents. | T3 |

Teams can reduce implementation effort, accelerate onboarding, and improve code consistency.

## D. Software testing and quality assurance

| ID | Use case | Tier |
| --- | --- | --- |
| QA-01 | Generate unit tests for existing or proposed code. | T1 |
| QA-02 | Generate integration and system test scenarios from specifications. | T1 |
| QA-03 | Identify missing test coverage and propose additional tests. | T2 |
| QA-04 | Generate synthetic test data and representative edge cases. | T1 |
| QA-05 | Inspect failed test runs through engineering tools and suggest root causes. | T3 |
| QA-06 | Generate regression tests from reported defects using relevant repository context. | T2 |

Teams can broaden coverage, catch regressions earlier, and reduce test authoring effort.

## E. CI/CD and DevOps engineering

| ID | Use case | Tier |
| --- | --- | --- |
| DO-01 | Generate and maintain CI/CD pipeline configuration files. | T1 |
| DO-02 | Analyze supplied build failures and compiler diagnostics. | T1 |
| DO-03 | Diagnose CI pipeline failures using tool-accessed logs and repository context. | T3 |
| DO-04 | Recommend dependency and build-system optimizations. | T2 |
| DO-05 | Generate deployment scripts, infrastructure configurations, and rollback procedures. | T1 |

Teams can spend less time troubleshooting and improve build and deployment reliability.

## F. Cybersecurity and secure software development

| ID | Use case | Tier |
| --- | --- | --- |
| SC-01 | Review source code for potential security vulnerabilities. | T1 |
| SC-02 | Analyze dependency vulnerability reports and recommend remediation. | T2 |
| SC-03 | Generate defensive threat models from system architecture descriptions. | T1 |
| SC-04 | Evaluate code against secure development guidelines and standards. | T2 |
| SC-05 | Summarize security findings and draft remediation tickets for authorized review and submission. | T3 |

Teams can identify potential issues earlier and focus remediation effort. Verify AI-generated findings independently with established security tools and human review.

## G. Documentation and knowledge management

| ID | Use case | Tier |
| --- | --- | --- |
| KM-01 | Generate and update technical documentation from source code. | T2 |
| KM-02 | Answer engineering questions using organizational repositories and documentation. | T2 |
| KM-03 | Generate developer onboarding guides and technical tutorials. | T2 |
| KM-04 | Summarize architecture decisions, technical discussions, and design reviews. | T1 |
| KM-05 | Provide an interactive organizational engineering knowledge assistant. | T2 |

Teams can find engineering knowledge faster and rely less on individual subject-matter experts.

## H. Defect management and software maintenance

| ID | Use case | Tier |
| --- | --- | --- |
| DM-01 | Analyze defect reports and suggest potential causes. | T1 |
| DM-02 | Identify duplicate or related defects using semantic similarity. | T2 |
| DM-03 | Recommend source-code changes to resolve reported defects. | T2 |
| DM-04 | Prioritize defects using severity, impact, and historical context. | T2 |
| DM-05 | Assist with controlled defect resolution and validation workflows. | T3 |

Teams can improve triage, shorten time to resolution, and reduce maintenance effort.

## I. Engineering operations and decision support

| ID | Use case | Tier |
| --- | --- | --- |
| EO-01 | Generate engineering status reports from project data. | T3 |
| EO-02 | Summarize development velocity, quality metrics, and delivery performance. | T3 |
| EO-03 | Identify emerging engineering risks and recurring delivery bottlenecks. | T2 |
| EO-04 | Generate technical recommendations from engineering metrics and trends. | T2 |
| EO-05 | Provide natural-language queries over engineering project information. | T3 |

Teams can access project evidence faster and use it to inform delivery decisions.

## J. AI-assisted engineering automation

| ID | Use case | Tier |
| --- | --- | --- |
| AG-01 | Execute approved multi-step engineering workflows using specialized LLM agents. | T3 |
| AG-02 | Coordinate specialized coding, testing, documentation, and review agents. | T3 |
| AG-03 | Integrate LLM-based engineering workflows with GitLab, Jira, and other engineering platforms. | T3 |
| AG-04 | Use controlled agents to operate development tools and engineering environments. | T3 |
| AG-05 | Automate portions of the software development lifecycle with approval and validation gates. | T3 |

Teams can reduce manual handoffs and reuse controlled workflows across engineering tasks.

## Initial priorities

| Order | Use case | Tier | Catalog IDs | First deliverable |
| --- | --- | --- | --- | --- |
| 1 | AI coding assistant | T1 | SD-01, SD-02, SD-03 | Generate, explain, and refactor code supplied in chat or an IDE. |
| 2 | Automated unit test generation | T1 | QA-01 | Draft runnable unit tests and relevant edge cases for supplied code. |
| 3 | Software requirements analysis | T1 | RE-01, RE-02, RE-03 | Turn an informal request into reviewable requirements and testable acceptance criteria. |
| 4 | Build failure analysis | T1 | DO-02 | Explain a developer-supplied build log and cite the diagnostic evidence. |
| 5 | Engineering knowledge assistant | T2 | KM-02, KM-05 | Answer questions using indexed, authorized sources and cite them. |
| 6 | Repository-aware code review | T2 | SD-06 | Review a supplied merge-request diff against authorized repository context and standards. |
| 7 | Technical documentation generation | T2 | KM-01 | Draft API, README, or design documentation grounded in repository source. |
| 8 | GitLab engineering workflow assistant | T3 | AG-03 | Summarize authorized issues, merge requests, and CI results with source links. |
