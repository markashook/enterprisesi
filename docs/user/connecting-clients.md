# Connect an editor or API client

Choose an OpenAI-compatible provider in your client and use these settings:

| Setting | Value |
| --- | --- |
| Base URL | `http://127.0.0.1:<port>/v1`, using the configured port. The default is `http://127.0.0.1:4000/v1`. |
| API key | Your assigned [API Gateway](../engineering/architecture.md#api-gateway) key |
| Model | A name the [API Gateway](../engineering/architecture.md#api-gateway) returns from /v1/models |

The [API Gateway](../engineering/architecture.md#api-gateway) listens on your workstation. Use it for all client requests. The [Inference Runtime](../engineering/architecture.md#inference-runtime) is inside the container network.

## Find a model and try a request

In a shell where `OPENAI_API_KEY` is set, list the models. Set `OPENAI_BASE_URL` to your configured base URL if your workstation uses a different port.

```bash
gateway_url="${OPENAI_BASE_URL:-http://127.0.0.1:4000/v1}"
curl "${gateway_url%/}/models" \
  -H "Authorization: Bearer $OPENAI_API_KEY"
```

Copy an ID from the response into your client. Managed workstations may offer approved-chat or approved-code.

Send a short prompt in the client. If it cannot connect, check that the [API Gateway](../engineering/architecture.md#api-gateway) is running. For HTTP 401, verify the key. For an unavailable model, confirm the exact model ID returned by the [API Gateway](../engineering/architecture.md#api-gateway). [API key setup](api-key-use.md)
