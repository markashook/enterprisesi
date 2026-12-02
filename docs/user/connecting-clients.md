# Connect an editor or API client

Choose an OpenAI-compatible provider in your client and use these settings:

| Setting | Value |
| --- | --- |
| Base URL | http://127.0.0.1:4000/v1 |
| API key | Your assigned gateway key |
| Model | A name the gateway returns from /v1/models |

The gateway listens on your workstation. Use it for all client requests. The model runtime is inside the container network.

## Find a model and try a request

In a shell where OPENAI_API_KEY is already set, list the models:

```bash
curl http://127.0.0.1:4000/v1/models \
  -H "Authorization: Bearer $OPENAI_API_KEY"
```

Copy an ID from the response into your client. Managed workstations may offer approved-chat or approved-code.

Send a short prompt in the client. If it cannot connect, check that the gateway is running. For HTTP 401, verify the key. For an unavailable model, confirm the exact model ID returned by the gateway. [API key setup](api-key-use.md)
