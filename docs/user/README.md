# Connect to EnterpriseSI

EnterpriseSI lets you use language models running on your workstation. To connect an editor, chat app, or other client, you need:

1. **[API Gateway](../engineering/architecture.md#api-gateway) URL:** Use the port configured by your administrator. The default URL is `http://127.0.0.1:4000/v1`.
2. **API key:** Ask your administrator for the managed package key.
3. **Model name:** Use an alias listed by your [API Gateway](../engineering/architecture.md#api-gateway). A managed alias might be approved-chat.

| Client or task | Guide |
| --- | --- |
| An app that accepts an OpenAI-compatible URL | [Connect a client](connecting-clients.md) |
| API key setup | [Use an API key](api-key-use.md) |
| Continue in an editor | [Set up Continue](continue-dev.md) |
| Browser chat | [Use Open WebUI](open-webui.md) |
