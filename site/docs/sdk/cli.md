# The command line

> uplink: make a space, read and send, and moderate it from a shell or a script.

`uplink` makes a space for your platform and runs its chat from a terminal, a script or a server, with no code of your own. It is built on the Rust library and speaks to the same relays as the app.

```
cargo install --git https://github.com/UplinkMessenger/uplink-sdk uplink-cli
```

## Make a space

```
$ uplink new "Acme Lobby"
# Acme Lobby: a space owned by a new key. Keep both lines, the key secret.
# UPLINK_KEY is the owner: whoever holds it decides who may write, moderate and ban.
UPLINK_KEY=5c1e…
# UPLINK_SPACE is its link: anyone who opens it, in Uplink or a browser, can join.
UPLINK_SPACE=https://satellite.im/join/#…
```

Keep the two lines: put them in your shell, a `.env` file or a service's environment, and every other command reads them. With `UPLINK_KEY` already set, `uplink new` makes the space for that key instead of a new one. `--kind voice` (or `files`, `open`) makes another kind, and `--relay relay.acme.example` puts it on [a relay of your own](https://uplinkmessenger.com/docs/sdk/spaces/#relay).

## Every command

| Command | What it does |
| --- | --- |
| `uplink new <name>` | Makes a key and a space it owns, and prints both. `--kind`, `--relay`. |
| `uplink keys` | Makes a key alone. |
| `uplink id` | The id of `UPLINK_KEY`: what others see you as. |
| `uplink info [<link>]` | What a link holds: its name, kind, owner and relay, as JSON. |
| `uplink tail [--for <s>]` | The chat as JSON lines: what is held, then what comes, for `s` seconds or until stopped. |
| `uplink send <text>` | Writes a message. `--reply <id>` answers one, `--thread <id>` puts it in one's thread, `--embed <json>` puts a card under it ([Cards in messages](https://uplinkmessenger.com/docs/sdk/embeds/#cli)). |
| `uplink people` | Who is there now. |
| `uplink roster` | The roles, as the space's signed roster says them. |
| `uplink role <id> <role>` | Gives someone a role: `moderator`, `member`, one of the space's own, or `admin` (the owner alone). |
| `uplink ban <id>`, `unban <id>` | Puts someone out and keeps them out, or lets them back. |
| `uplink remove <id>` | Puts someone out now; they may come back. |
| `uplink mute <id>`, `unmute <id>` | Mutes someone's microphone in the space's calls, for everyone. |
| `uplink delete <message id>` | Takes a message away. |
| `uplink keep` | Stays in the space, coming back when the connection drops: hands the history and the roster to whoever comes, and says the roster again now and then. Run it on a server ([A global chat](https://uplinkmessenger.com/docs/sdk/global-chat/) has a systemd unit). |

Moderating commands answer with a line of JSON such as `{"ok":true,"did":"ban","id":"77d0…","role":null,"rosterVersion":4}`, and stop with an error if your key's role doesn't allow it.

## Options and the environment

| Option | Or | What |
| --- | --- | --- |
| `--key <hex>` | `UPLINK_KEY` | Your key: 64 hex digits. |
| `--space <link>` | `UPLINK_SPACE` | The space's link. |
| `--hub <url>` | `UPLINK_HUB` | The relay's hub. Otherwise the relay the link names, or `wss://satellite.im/hub`. |
| `--name <name>` | `UPLINK_NAME` | The name you write under. Otherwise the space's name. |

## Reading the chat from a script

`uplink tail` prints one JSON object a line, so anything that reads lines can follow a space:

```
{"type":"message","id":"9c1f…","from":"3f9a…","name":"Ada","text":"hi all","at":1765400000000,"edited":null,"replyTo":null,"thread":null}
{"type":"edited","id":"9c1f…","text":"hi, all"}
{"type":"deleted","id":"9c1f…"}
{"type":"hello","id":"3f9a…","name":"Ada","username":"ada"}
{"type":"left","id":"3f9a…"}
{"type":"roster","version":5}
{"type":"removed","banned":false}
{"type":"closed"}
```

For example, every message that mentions your product, into a file:

```
uplink tail | jq -c 'select(.type == "message" and (.text | test("acme"; "i")))' >> mentions.jsonl
```

---

This page on the web: https://uplinkmessenger.com/docs/sdk/cli/
