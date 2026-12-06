# Use an API key

Your API key lets your client send requests through the local [API Gateway](../engineering/architecture.md#api-gateway). For a managed workstation, ask your administrator for the key.

In your client, select an OpenAI-compatible provider and enter the base URL for your configured loopback port. The default is `http://127.0.0.1:4000/v1`. Paste your key into the API key field. Command-line clients commonly read `OPENAI_API_KEY` and `OPENAI_BASE_URL` from their environment. Direct HTTP requests use the `Authorization: Bearer` header followed by the key.

Keep the key out of source control, screenshots, and logs. If the [API Gateway](../engineering/architecture.md#api-gateway) returns HTTP 401, check the key and verify that the client is sending it to the local [API Gateway](../engineering/architecture.md#api-gateway). If it returns HTTP 404 for a model, check that you're using a name from the [API Gateway](../engineering/architecture.md#api-gateway)'s model list.

[See how to list models and test a connection](connecting-clients.md).
