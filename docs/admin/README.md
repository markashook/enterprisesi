# EnterpriseSI Local Runtime and Gateway — Administrator Documentation

## Overview

This directory contains administrator documentation for deploying and managing the EnterpriseSI Local Runtime and Gateway package on enterprise Windows workstations.

For the separate online Linux-container lab stack, use the
[WSL2 deployment guide](../../deployments/wsl2/README.md), including its migration,
resource tuning, validation, and shutdown instructions. The Windows service
procedures below do not manage containers.

## Contents

| Document                        | Description                                           |
|---------------------------------|-------------------------------------------------------|
| [install.md](install.md)        | Installation guide                                    |
| [repair.md](repair.md)          | Repair guide                                         |
| [uninstall.md](uninstall.md)    | Uninstall guide                                      |
| [configuration.md](configuration.md) | Configuration reference                         |
| [firewall.md](firewall.md)      | Firewall behavior and limitations                    |
| [model-policy.md](model-policy.md) | Model policy and approved models                  |
| [troubleshooting.md](troubleshooting.md) | Troubleshooting guide                        |
| [threat-model.md](threat-model.md) | Security threat model                             |

## Architecture Summary

```
User Client (e.g., Continue.dev, Open WebUI)
      |
      | HTTP (OpenAI API) - requires API key
      v
LiteLLM  [http://127.0.0.1:4000]  [EnterpriseSI-LiteLLM service]
      |
      | HTTP (Ollama API) - internal only
      v
Ollama   [http://127.0.0.2:11434] [EnterpriseSI-Ollama service]
      |
      v
Models  [C:\ProgramData\EnterpriseSI\Models]
```

Both services run under the local service account `svc_EnterpriseSI`. Users connect only to LiteLLM. Ollama is a protected backend service.

## Quick Reference

| Item                  | Value                                          |
|-----------------------|------------------------------------------------|
| LiteLLM Endpoint      | http://127.0.0.1:4000                          |
| Ollama Endpoint       | http://127.0.0.2:11434 (backend only)          |
| Install Root          | C:\Program Files\EnterpriseSI                  |
| ProgramData Root      | C:\ProgramData\EnterpriseSI                    |
| Service Account       | svc_EnterpriseSI                               |
| Ollama Service        | EnterpriseSI-Ollama                            |
| LiteLLM Service       | EnterpriseSI-LiteLLM                           |
| Firewall Rule Prefix  | EnterpriseSI-                                  |
| Registry Key          | HKLM:\Software\EnterpriseSI\LocalRuntimeGateway|
| Install Log           | C:\ProgramData\EnterpriseSI\Logs\Install\install.log |
