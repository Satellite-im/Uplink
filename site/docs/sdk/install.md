# Install

> Add the library for your language to a project, or install the command line.

Until the libraries are published, each is added from the repository, [github.com/UplinkMessenger/uplink-sdk](https://github.com/UplinkMessenger/uplink-sdk). The command line is installed with Cargo.

## The library

```ts
# Not on npm yet: build it from the repository, then add it to your project.
git clone https://github.com/UplinkMessenger/uplink-sdk
cd uplink-sdk/js && npm install && npm run build && cd -
npm install ./uplink-sdk/js
```

```rust
# Cargo.toml: from the repository until it is on crates.io.
[dependencies]
uplink-core = { git = "https://github.com/UplinkMessenger/uplink-sdk" }
tokio = { version = "1", features = ["full"] }
```

```go
# The module is in the repository's go/ folder.
go get github.com/UplinkMessenger/uplink-sdk/go@main
```

```dart
# pubspec.yaml: from the repository until it is on pub.dev. Flutter apps the same.
dependencies:
  uplink_sdk:
    git:
      url: https://github.com/UplinkMessenger/uplink-sdk
      path: dart
```

| Language | Needs | Then |
| --- | --- | --- |
| TypeScript | Node 22 or later (for its WebSocket), or a browser, Deno or Bun | `import { Keys, Space, Hub, SpaceChat } from '@satellite-im/uplink-sdk'`. On an older Node, pass a WebSocket in: `Hub.connect(url, keys, device, { WebSocket })` with the `ws` package's. |
| Rust | A Tokio runtime | `use uplink_core::{Keys, Space, Hub, SpaceChat};` |
| Go | Go 1.26 | `import uplink "github.com/UplinkMessenger/uplink-sdk/go"` |
| Dart | Dart 3.5, or Flutter | `import 'package:uplink_sdk/uplink_sdk.dart';` |

## The command line

```
cargo install --git https://github.com/UplinkMessenger/uplink-sdk uplink-cli
```

That puts `uplink` on your path. [The command line](https://uplinkmessenger.com/docs/sdk/cli/) says what it does.

## A relay to try it against

Everything works against Uplink's own relays, `wss://satellite.im/hub`, with no account and nothing to sign up for: your key is your account. To test without touching them, run a relay on your own computer from [uplink-relay](https://github.com/UplinkMessenger/uplink-relay):

```
git clone https://github.com/UplinkMessenger/uplink-relay
cd uplink-relay && dart pub get && dart run bin/relay.dart --port 8787
```

and connect to `ws://127.0.0.1:8787/hub` instead. [Run your own relay](https://uplinkmessenger.com/docs/self-hosting/) covers running one for real.

## The examples on these pages

Every example in these docs is a piece of a file in `sdk/` of [uplink-docs](https://github.com/UplinkMessenger/uplink-docs), and those files are compiled against the libraries before the docs are published:

```
node sdk/check.mjs ../uplink-sdk
```

So what you copy from here builds. If one doesn't, it is a bug in the docs: tell us.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/install/
