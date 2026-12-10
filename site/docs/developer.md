# Developer docs

> For people reading, building or scripting Uplink: how it is built, and both of its APIs.

These pages are for people reading or changing Uplink's source, running their own relay, or driving the app from a script. Everything here is open source under the MIT License (the helpers that reach other chat networks, in uplink-bridges, are under the AGPL-3.0, as the mautrix libraries they are built on): [github.com/InfamousVague/ghost-messaging](https://github.com/InfamousVague/ghost-messaging). For how to use the app, see [the docs](https://uplinkmessenger.com/docs/).

## The source

[**How the app is built**The major parts, where each lives, and what it talks to.](https://uplinkmessenger.com/docs/developer/architecture/) [**How the parts work together**A text, a message, a call, pairing and a plugin, followed from the tap to the wire.](https://uplinkmessenger.com/docs/developer/flows/) [**Build, test and run it**The app and the relay from source, the tests, the scripts, and how the code is commented.](https://uplinkmessenger.com/docs/developer/build/)

## APIs

[**API overview and Postman**The two APIs, how each is reached and signed, and one collection of both.](https://uplinkmessenger.com/docs/developer/api/) [**App API**Control a running app: every method, what it takes and what it answers.](https://uplinkmessenger.com/docs/developer/app-api/) [**Relay server API**The relay's HTTP routes: files, the Marketplace, feedback and the rest.](https://uplinkmessenger.com/docs/developer/relay-api/) [**The hub and pairing protocols**What an app says to the relay over a WebSocket.](https://uplinkmessenger.com/docs/developer/hub/)

## Building on Uplink?

To give your own platform, site or game a chat on Uplink, or to run a space from a server, use the SDK: libraries for TypeScript, Rust, Go and Dart, and a command line.

[**Uplink SDK**Make a space, read and write its chat, and moderate it, from code.](https://uplinkmessenger.com/docs/sdk/)

## Making a plugin?

Plugins need none of this: a plugin is one file, written by hand. [Build a plugin](https://uplinkmessenger.com/docs/build-a-plugin/) is where that starts.

---

This page on the web: https://uplinkmessenger.com/docs/developer/
