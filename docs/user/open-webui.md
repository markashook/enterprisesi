# Connect Open WebUI

Open WebUI is an optional browser client. Install and manage it separately if your administrator permits it.

In **Admin Panel > Connections**, add an OpenAI-compatible connection:

| Setting | Value |
| --- | --- |
| Base URL | The configured loopback URL for a client running on the Windows workstation. The default is `http://127.0.0.1:4000/v1`. |
| API key | The key your administrator supplied |

An Open WebUI server running inside a container or virtual machine has its own loopback address. Use a client running on the Windows host for the managed [API Gateway](../engineering/architecture.md#api-gateway)'s loopback endpoint. [See the client setup guide](connecting-clients.md).
