# Continue.dev Configuration

## Overview

[Continue.dev](https://continue.dev) is an open-source silicon intern for coding in VS Code and JetBrains IDEs. You can connect it to your local EnterpriseSI gateway.

## Configuration

Edit your Continue.dev configuration file (`~/.continue/config.json` or via the Continue extension settings):

```json
{
  "models": [
    {
      "title": "EnterpriseSI - Chat",
      "provider": "openai",
      "model": "approved-chat",
      "apiBase": "http://127.0.0.1:4000",
      "apiKey": "<your-api-key>"
    },
    {
      "title": "EnterpriseSI - Code",
      "provider": "openai",
      "model": "approved-code",
      "apiBase": "http://127.0.0.1:4000",
      "apiKey": "<your-api-key>"
    }
  ]
}
```

Replace `<your-api-key>` with your actual API key.

For the [WSL2 lab stack](../../deployments/wsl2/README.md), use the configured
alias such as `local/granite3.1-dense:8b-instruct-q4_K_M` instead of the native
package's example aliases, and set `apiBase` to `http://127.0.0.1:4000/v1`.
Ollama has no published host port in the container deployment.

## Notes

- Use `http://127.0.0.1:4000` as the API base — this is the LiteLLM gateway
- Do not point Continue.dev directly at Ollama (`http://127.0.0.2:11434`)
- Available model names depend on what your administrator has approved
- Model installation is administrator-managed
