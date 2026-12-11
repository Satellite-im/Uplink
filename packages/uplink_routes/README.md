# uplink_routes

The routes [Uplink](https://uplinkmessenger.com) uses that need no internet, and the interface every route meets. Split
out of the app on 2026-12-10, as its book's first chapter says they were designed to be.

| File | What it is |
|---|---|
| `carrier.dart` | `Carrier`: what a route is to Uplink's switchboard (send a sealed packet to a peer, say what arrived, up or down), `Peer`, and `packetMost` (60 KiB), the longest packet any route carries |
| `lan/` | The local network: devices find each other on the same Wi-Fi with no router's internet needed, check each other with a short exchange of words, and carry packets over TCP |
| `lora/` | LoRa radios through Meshtastic: a radio over USB serial (or Bluetooth on a phone), packets cut to the radio's size and put back together |

Everything a route carries is already sealed by [uplink-crypto](https://github.com/UplinkMessenger/uplink-crypto)
before it reaches it; a route only moves bytes. The platform halves (Android's multicast lock and USB serial) are in the
app, reached over the `ghost_messaging/lan` and `ghost_messaging/lora_usb` channels.

```
flutter pub get
flutter test
```

How the routes fit with the relay, the direct route and SMS is in
[Uplink: Under the Hood](https://uplinkmessenger.com/docs/under_the_hood/), Part Three.

MIT licence.
