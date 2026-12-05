# Uplink's bridges

The helper programs Uplink (github.com/Satellite-im/Uplink) runs beside itself to reach other chat networks, one Go
program per network, each speaking JSON lines over stdin and stdout:

| Folder | Network | Built on |
| --- | --- | --- |
| `signal/` | Signal | see its `SOURCE_URL` |
| `whatsapp/` | WhatsApp | see its `SOURCE_URL` |
| `matrix/` | Matrix | see its `SOURCE_URL` |
| `messenger/` | Facebook Messenger | see its `SOURCE_URL` |
| `instagram/` | Instagram | see its `SOURCE_URL` |
| `linkedin/` | LinkedIn | see its `SOURCE_URL` |
| `slack/` | Slack | see its `SOURCE_URL` |
| `discord/` | Discord | see its `SOURCE_URL` |
| `twitter/` | X | see its `SOURCE_URL` |
| `gmessages/` | Google Messages | see its `SOURCE_URL` |

Each folder is its own Go module with its own `LICENSE` and, where it has one, `PROTOCOL.md`. The account helpers'
shared protocol is in `ACCOUNT_HELPERS.md`. Uplink builds them with its `tool/build-*sidecar.sh` scripts.
