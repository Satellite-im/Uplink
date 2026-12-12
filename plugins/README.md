# Uplink's plugins

Plugins for [Uplink](https://uplinkmessenger.com) that are files rather than part of the app: packs in the
`ghost-plugin/1` format (`.uplinkplugin`). A pack is data, never code: one JSON file of rules that Uplink compiles into
the same hooks its own plugins use, and the only kind of plugin the app takes in while it runs. This is where they are
written (Matt, 2026-12-11: "make sure the plugins and bridges are all in their own respective monorepos").

| Folder | What it is |
| --- | --- |
| `examples/` | Two complete packs to load in Developer mode, try, and make your own from (`examples/README.md`) |

Where the rest is:

- The format itself, in plain Dart: [uplink-plugin-kit](https://github.com/UplinkMessenger/uplink-plugin-kit).
- The other networks (Telegram, Signal, WhatsApp and the rest), which are plugins that run on helper programs:
  [uplink-bridges](https://github.com/UplinkMessenger/uplink-bridges).
- The plugins built into the app (the Marketplace's own shelves) are Dart compiled into it, in
  [Uplink](https://github.com/UplinkMessenger/Uplink)'s `lib/plugins`.
- The guide: Build a plugin, in Uplink's docs.

Uplink holds this repository as a submodule at `plugins/`.

## Licence

The MIT License (`LICENSE`), as Uplink is.
