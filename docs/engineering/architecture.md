# EnterpriseSI target architecture

**Status:** Proposed

Centrally manage model access, evaluation, and governance while giving engineering applications reusable services for inference, knowledge retrieval, and tool access. The pilot design will define workstation capacity and where shared services run.

## Managed runtime target

Use WSLC for the managed workstation runtime. Run the model runtime and API gateway inside WSLC containers on a dedicated internal network. Publish the authenticated API gateway on loopback. Keep the model runtime reachable through the WSLC network for gateway requests.

Limit native Windows services to management tooling and security shims. The draft `EnterpriseSI-Manager` service illustrates that boundary. It supervises the WSLC workloads and authorizes local management requests on a named pipe. MECM owns package deployment and lifecycle. Plan the local service identity, host access controls, and offline artifacts around the WSLC runtime.

[MECM installer](../../scripts/Install-EnterpriseSI.ps1) · [Package configuration](../../config/enterprisesi.package.json) · [Manager](../../runtime-broker/internal/broker/broker.go) · [WSLC supervisor](../../runtime-broker/internal/supervisor/supervisor.go)

## Logical service boundaries

```mermaid
flowchart LR
    Clients["IDE, web UI, CI, and engineering apps"] --> Gateway["Authenticated API gateway"]
    Gateway --> Inference["Model runtime"]
    Clients --> Retrieval["T2 · Authorized retrieval"]
    Retrieval --> Sources["Approved repositories and documents"]
    Retrieval --> Gateway
    Clients --> Workflows["T3 · Workflow service"]
    Workflows --> Gateway
    Workflows --> Retrieval
    Workflows --> Tools["Scoped GitLab, Jira, and CI connectors"]
    Controls["Identity, data policy, audit, and evaluation"] -.-> Gateway
    Controls -.-> Retrieval
    Controls -.-> Workflows
```

| Capability | Proposed contract |
| --- | --- |
| Model access | Use the OpenAI-compatible gateway API and approved model aliases. Track the model version behind each alias, define request limits and key lifecycle, and evaluate quality and latency per model and hardware profile. |
| Knowledge integration | Ingest approved sources with repository, revision, location, and access metadata. Enforce source permissions during retrieval. Cite retrieved evidence and update or remove indexed content when permissions or source content change. |
| Developer integration | Reuse the gateway and service contracts across chat, IDE, command-line, GitLab CI, and engineering applications. Pass the caller identity through workflows requiring access to engineering data. |
| Agent execution | Broker tool calls through scoped connectors. Begin with reads. For approved write workflows, bind approvals to the proposed action and target, isolate execution, validate results, and record the outcome. |
| Security and governance | Authenticate API gateway access and keep host listeners on loopback. Keep the model runtime behind the gateway. Define secret handling, team isolation, audit access, and prompt, source, and output retention before using organizational data. Treat retrieved content and tool responses as data. |
| Model evaluation | Use versioned engineering tasks and scoring rubrics to measure correctness, groundedness, and security-related review quality across model or prompt changes. |
| Operational observability | Measure latency, errors, token usage, throughput, and GPU and memory use by model and deployment profile. Associate resource use with workloads for capacity and cost accounting. Capture audit metadata without collecting raw prompt content by default. |

Retrieval and workflow services own their application permissions. Keep the current endpoint bindings while evaluating shared WSLC capacity as a separate deployment decision. Before any shared deployment, record its topology, service ownership, identity and isolation model, capacity and recovery requirements, and operating costs.

Key decisions for the pilot are the inference location, identity and key provisioning, permitted data, model and hardware profiles, and who owns support. The [roadmap](roadmap.md) defines the evidence needed at each phase.
