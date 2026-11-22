# Model Policy

This policy describes the native Windows package. The
[WSL2 lab stack](../../deployments/wsl2/README.md#models-configuration-and-network-boundaries)
instead provisions its configured model list online during startup, then
isolates runtime Ollama. It does not implement the approved-registry policy below.

## Overview

The EnterpriseSI package does **not** install model content. Models are delivered by separate packages and placed under `C:\ProgramData\EnterpriseSI\Models`.

## Approved Models

The approved model list is defined in `config/approved-models.example.json`. This file must be customized for your deployment and the active version placed at:

```
C:\ProgramData\EnterpriseSI\Config\approved-models.json
```

LiteLLM will only expose model aliases defined in the approved list. Requests for other model names are rejected.

## Adding or Changing Approved Models

1. Edit the approved models configuration to add or modify model aliases.
2. Run the repair script to re-render the LiteLLM configuration:
   ```
   .\scripts\Repair-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
   ```
3. Validate the configuration:
   ```
   .\scripts\Test-EnterpriseSI.ps1 -ConfigPath .\config\enterprisesi.package.json
   ```

## Model Content Packages

Model content packages are expected to:
1. Place model files or registry references under `C:\ProgramData\EnterpriseSI\Models`
2. Be installed and uninstalled independently of this package
3. Not interfere with the EnterpriseSI service configuration

## Runtime Model Pulls

By default, runtime model pulls are **disabled** (`RuntimeModelPullsEnabled: false`).

If runtime pulls are required:
1. Set `RuntimeModelPullsEnabled: true` in `config/enterprisesi.package.json`
2. Set `ApprovedModelRegistryUrl` to the approved internal registry URL
3. Run repair to apply the updated configuration
4. Validate that only the approved registry is reachable

**Security note:** Enabling runtime model pulls increases risk. Ensure the approved registry URL points to an internal, controlled registry. Public Internet model pulls are not supported.

## Users Cannot Pull Models

There is no supported user-facing path to pull arbitrary models:
- LiteLLM rejects requests for unapproved model aliases
- The Ollama API pull endpoint is not accessible to users (Ollama binds to `127.0.0.2`, not `127.0.0.1`)
- ACLs prevent users from writing to the Models directory
