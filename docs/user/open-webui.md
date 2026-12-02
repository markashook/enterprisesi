# Connect Open WebUI

Open WebUI is an optional browser client. Install and manage it separately if your administrator permits it.

In **Admin Panel > Connections**, add an OpenAI-compatible connection:

| Setting | Value |
| --- | --- |
| Base URL | http://127.0.0.1:4000/v1 for a client running directly on the same workstation |
| API key | The key your administrator supplied |

An Open WebUI server running inside a container or virtual machine has its own loopback address. Use a client running on the Windows host for the managed gateway's loopback endpoint. [See the client setup guide](connecting-clients.md).
