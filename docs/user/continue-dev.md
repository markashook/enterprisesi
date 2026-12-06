# Continue.dev Configuration

## Overview

[Continue.dev](https://continue.dev) is an open-source silicon intern for coding in VS Code and JetBrains IDEs. You can connect it to your local EnterpriseSI [API Gateway](../engineering/architecture.md#api-gateway).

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

Replace `<your-api-key>` with your actual API key. The examples use the default [API Gateway](../engineering/architecture.md#api-gateway) address. If your workstation uses a different port, update both `apiBase` values.

## Notes

- Available model names depend on what your administrator has approved
- Model installation is administrator-managed
