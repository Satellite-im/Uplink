# Uplink SDK

> Put Uplink's sealed chat in your own platform: a global chat, a bot, a moderation tool, from TypeScript, Rust, Go or Dart.

The Uplink SDK lets your own platform, site, game or service take part in Uplink from code: make a space, read what is said in it, write, and moderate it. What is said is sealed end to end exactly as in the app. The relay carries bytes it can't read, and the people in a space can be in the Uplink app, in a browser at its link, or in your program.

> **Early days.** The SDK is new and is built in the open at [github.com/UplinkMessenger/uplink-sdk](https://github.com/UplinkMessenger/uplink-sdk). It isn't on npm, crates.io or pub.dev yet, so it is installed from the repository ([Install](https://uplinkmessenger.com/docs/sdk/install/)), and names may still change before a first release.

## A first program

A key for your platform, a space that key owns, a connection to Uplink's relay, and a message. Choose a language above or on the example: every example in these pages follows the choice.

```ts
import { Hub, Keys, Space, SpaceChat } from '@satellite-im/uplink-sdk';

const keys = Keys.generate(); // your platform's key: keep keys.scalarHex somewhere safe
const space = Space.create('Lobby', keys); // a space that key owns
const hub = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
const chat = await SpaceChat.open(hub, space, 'Lobby');

chat.on((e) => {
  if (e.type === 'message') console.log(`${e.message.name}: ${e.message.text}`);
});
await chat.send('Welcome to the lobby!');
console.log('Anyone can join at', space.link);
```

```rust
use uplink_core::{ChatEvent, Hub, Keys, Space, SpaceChat};

#[tokio::main]
async fn main() -> Result<(), uplink_core::Error> {
    let keys = Keys::generate(); // your platform's key: keep keys.scalar_hex() somewhere safe
    let space = Space::create("Lobby", Some(&keys)); // a space that key owns
    let hub = Hub::connect("wss://satellite.im/hub", keys, "lobby-bot").await?;
    let chat = SpaceChat::open(&hub, space.clone(), "Lobby").await?;

    let mut events = chat.events();
    chat.send("Welcome to the lobby!").await?;
    println!("Anyone can join at {}", space.link());
    while let Ok(e) = events.recv().await {
        if let ChatEvent::Message(m) = e {
            println!("{}: {}", m.name, m.text);
        }
    }
    Ok(())
}
```

```go
package main

import (
	"context"
	"fmt"
	"log"

	uplink "github.com/UplinkMessenger/uplink-sdk/go"
)

func main() {
	ctx := context.Background()
	keys, err := uplink.GenerateKeys() // your platform's key: keep keys.ScalarHex() somewhere safe
	if err != nil {
		log.Fatal(err)
	}
	space := uplink.CreateSpace("Lobby", keys) // a space that key owns
	hub, err := uplink.Connect(ctx, "wss://satellite.im/hub", keys, "lobby-bot")
	if err != nil {
		log.Fatal(err)
	}
	chat, err := uplink.OpenChat(ctx, hub, space, "Lobby")
	if err != nil {
		log.Fatal(err)
	}

	chat.On(func(e uplink.ChatEvent) {
		if m, ok := e.(uplink.MessageEvent); ok {
			fmt.Printf("%s: %s\n", m.Message.Name, m.Message.Text)
		}
	})
	if _, err := chat.Send("Welcome to the lobby!"); err != nil {
		log.Fatal(err)
	}
	fmt.Println("Anyone can join at", space.Link())
	<-hub.Done()
}
```

```dart
import 'package:uplink_sdk/uplink_sdk.dart';

Future<void> main() async {
  final keys = Keys.generate(); // your platform's key: keep keys.scalarHex somewhere safe
  final space = Space.create('Lobby', keys); // a space that key owns
  final hub = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
  final chat = await SpaceChat.open(hub, space, 'Lobby');

  chat.events.listen((e) {
    if (e is MessageEvent) print('${e.message.name}: ${e.message.text}');
  });
  await chat.send('Welcome to the lobby!');
  print('Anyone can join at ${space.link}');
}
```

Run it and open the link it prints, in Uplink or in a browser. You are in the space with your program: what you write there, it prints.

## What it does today

- **Spaces:** make a space your key owns, or open one from its link. Text, voice, files and open spaces all have a chat.
- **Chat:** what the relay kept, new messages as they come, sending, replies, threads, editing, deleting, typing, and who is there.
- **Roles and moderation:** the space's roster, signed by its owner: roles and their permissions, moderators and admins, banning, removing, muting someone in calls, deleting anyone's message, and newcomers who can only read.
- **Connecting:** to Uplink's relays or one of your own, signed in with your key.
- **On a web page:** a space's chat in one tag, and a dashboard where its owner and admins run it ([Chat on a web page](https://uplinkmessenger.com/docs/sdk/web/), [The dashboard](https://uplinkmessenger.com/docs/sdk/dashboard/)).

Not yet: calls themselves, files, direct messages, and a circle's spaces as one. [What comes next](https://uplinkmessenger.com/docs/sdk/roadmap/) lists them.

## Four libraries, a command line and a tag

| Language | Library | Runs in |
| --- | --- | --- |
| TypeScript, JavaScript | `@satellite-im/uplink-sdk` | Browsers, Node 22 and later, Deno and Bun. |
| Rust | `uplink-core` | Anywhere Tokio runs. The reference the others are held to. |
| Go | `github.com/UplinkMessenger/uplink-sdk/go` | Go 1.26 and later. |
| Dart | `uplink_sdk` | Dart 3.5 and later, and Flutter on every platform, the web too. |
| A shell | `uplink` | A command line on the Rust library: [The command line](https://uplinkmessenger.com/docs/sdk/cli/). |
| A web page | `<uplink-chat>` | Any page, from one script tag, on the TypeScript library: [Chat on a web page](https://uplinkmessenger.com/docs/sdk/web/). |

Each library is written for its own language rather than wrapped around another, and all of them are tested against the same vectors and against the Rust library on a live relay, so a message written by one reads the same in the others and in the app.

## The four parts

1. **Keys:** who you are. A key's id is your name to everyone else, and a space made with your key is owned by it.
2. **A space:** its link holds all that is needed to find it and read it: its name, its secret seed, its owner and its kind.
3. **The hub:** one connection to a relay, signed in with your key.
4. **The chat:** a space's chat, opened over that connection.

[**Install**Add the library for your language, or the command line.](https://uplinkmessenger.com/docs/sdk/install/) [**A global chat for your platform**One space for everyone, with a bot and moderators.](https://uplinkmessenger.com/docs/sdk/global-chat/) [**Chat on a web page**One tag puts the chat on a page.](https://uplinkmessenger.com/docs/sdk/web/) [**The dashboard**Make a space and run it from a browser.](https://uplinkmessenger.com/docs/sdk/dashboard/) [**The command line**A space and its chat from a shell.](https://uplinkmessenger.com/docs/sdk/cli/) [**Keys**Make one, keep it, load it.](https://uplinkmessenger.com/docs/sdk/keys/) [**Spaces and links**Make a space and share its link.](https://uplinkmessenger.com/docs/sdk/spaces/) [**Chat**History, events, sending and replies.](https://uplinkmessenger.com/docs/sdk/chat/) [**Roles and moderation**The signed roster, bans and moderators.](https://uplinkmessenger.com/docs/sdk/moderation/)

## What stays private

The relay sees that your key connects, which rooms it is in, and when and how much it sends. It never sees a space's name, its messages or its roster: those are sealed with a key made from the link's seed, which the relay is never given. Anyone who has a space's link can join it and read it, so a link is shared as widely as the space is meant to be open. [The hub and pairing protocols](https://uplinkmessenger.com/docs/developer/hub/) describe the wire underneath.

## Licence

The SDK is open source under the MIT License, as the rest of Uplink is: use it in anything, open or closed, keeping the licence notice with it.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/
