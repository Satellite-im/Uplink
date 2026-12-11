# uplink_plugin_kit

The plugin format of [Uplink](https://uplinkmessenger.com), `ghost-plugin/1`, in plain Dart. A plugin from another
developer is data, never code: one JSON file of rules that Uplink compiles into the same hooks its own plugins use,
matched with a phrase language of its own instead of regular expressions, and signed by a reviewer before the
Marketplace lists it. Split out of the app on 2026-12-10, as its book's first chapter says it was designed to be.

| File | What it is |
|---|---|
| `format.dart` | The format's limits and vocabularies, ids, the text and addresses a pack may hold, and names that may not look like the app's |
| `manifest.dart` | Reading a `.uplinkplugin` file: every problem with its path and code, or the pack |
| `phrases.dart` | The phrase language a pack's rules match texts with |
| `lint.dart` | Warnings for a pack with no error: phrases too broad, unused tags, links |
| `canonical.dart` | The one byte form a pack is hashed and signed in |
| `review.dart`, `review_keys.dart` | The reviewer's signature on an approval, a withdrawal or a retirement, and the keys that may sign |
| `png.dart` | The checks on a pack's pictures |
| `names.dart` | The names of Uplink's own plugins (no pack may take one) and the icons a pack may draw, as data |

The relay checks a submitted pack with its own copy of these rules
([uplink-relay](https://github.com/UplinkMessenger/uplink-relay), `lib/market_pack.dart`), whose test reads this
package's lists. Two examples to start from are in Uplink's `examples/plugins`, and the guide is at
[/docs/plugins/](https://uplinkmessenger.com/docs/).

```
dart pub get
dart test
```

MIT licence.
