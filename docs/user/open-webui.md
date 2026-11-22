# Open WebUI Connection

## Overview

[Open WebUI](https://github.com/open-webui/open-webui) is a web-based language model interface. You can connect it to your local EnterpriseSI gateway.

> **Note:** The native Windows package does not install Open WebUI. The optional
> [WSL2 lab stack](../../deployments/wsl2/README.md) includes it at
> http://127.0.0.1:3000, preconfigured for the container-internal gateway
> `http://litellm:4000/v1`. Migrated WebUI databases may retain old connection
> settings; update them in **Admin Panel > Connections**.

## Connecting Open WebUI to LiteLLM

When configuring Open WebUI, point it to the LiteLLM endpoint:

- **OpenAI API Base URL:** `http://127.0.0.1:4000/v1`
- **API Key:** `<your-api-key>`

In Open WebUI settings, under **Connections** or **Admin Panel > Connections**:

1. Add an **OpenAI** connection
2. Set the URL to `http://127.0.0.1:4000/v1`
3. Set the API key to your assigned key
4. Save the connection

These loopback settings apply to a client on the host. Inside a WebUI container,
`127.0.0.1` refers to WebUI itself, not the gateway; use the internal address above
for the supplied WSL2 stack.

## Notes

- Use the LiteLLM endpoint (`http://127.0.0.1:4000`) — do NOT point Open WebUI directly at Ollama
- Only approved model aliases will be available
- Model installation is managed by your administrator
- The endpoint is loopback-only and not accessible from other machines
