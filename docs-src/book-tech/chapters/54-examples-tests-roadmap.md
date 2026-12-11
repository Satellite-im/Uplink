# 20. Worked examples, how it is tested, and what's next

The previous chapters described the pieces. This one puts them together: a bot that posts, a community embedded in another app with cards that open that app, and a keeper that keeps a space healthy. It then covers how four independent libraries are kept in agreement with each other and with the app, and closes with an honest line between what has shipped and what is still planned.

## The shape of a real deployment

```
    owner's key (offline)
          |  signs, once: "bot is an admin", "leaders are members",
          |                "newcomers comment"
          v
  +----------------+     sealed packets     +-------------------------+
  | your server    | <--------------------> |  relay's hub            |
  |  bot key       |                        |   feed space's room     |
  |  posts cards   |                        |   lobby space's room    |
  |  keeper        |                        +-----^-------------^-----+
  +----------------+                              |             |
                                                  |             |
                         +------------------------+--+   +------+--------+
                         | your app / site           |   | Uplink app    |
                         |  <uplink-chat mode=feed>  |   | (same link,   |
                         |  each visitor's own key   |   |  same spaces) |
                         +---------------------------+   +---------------+
```

> **Architecture.** Your server never sits between your users and their messages. It is one participant among many, with a key whose powers the owner granted, and it can be replaced or revoked by a single signed roster. Users' browsers talk to the relay directly.

## Example 1: a bot that posts

The simplest useful program: a key, a space, a connection, and messages.

### With no code at all

The command line makes the space and its owner key, then sends, tails and moderates from a shell.

```
uplink new "Acme Lobby"         # prints UPLINK_KEY and UPLINK_SPACE: keep both
uplink send "Welcome!"
uplink tail                     # the chat as JSON lines, held then live
uplink role <id> moderator      # also ban, unban, remove, mute, delete
```

Because `tail` prints one JSON object per line, anything that reads lines can follow a space: a log shipper, a search index, a script that watches for a product's name.

### In a program

A bot is the same steps in a library. In outline:

1. Load the bot's key from a secret, and the space from its link.
2. Connect to the hub under a device name of its own.
3. Open the space's chat under the name it writes as. The library joins, greets, and asks for history.
4. Listen for events (messages, hellos, roster changes, a close) and act.

```
const keys  = Keys.fromHex(process.env.UPLINK_KEY);
const space = Space.fromLink(process.env.UPLINK_SPACE);
const hub   = await Hub.connect('wss://satellite.im/hub', keys, 'lobby-bot');
const chat  = await SpaceChat.open(hub, space, 'Acme');
chat.on(async (e) => {
  if (e.type === 'message' && e.message.text === '!rules')
    await chat.send('Be kind. No spam.', { replyTo: e.message.id });
});
```

The same program reads almost line for line in Rust, Go and Dart.[^1]

> **Tip.** Everyone present says hello to each newcomer, and a newcomer says hello again each time it rejoins. If a bot greets people, it should remember whom it has greeted, or it will welcome the same person every time they reload the page.

> **Careful.** Go listeners run on the connection's own goroutine, so a Go bot should send from a goroutine of its own rather than block the listener.

## Example 2: a community inside your app, with cards

Take a trading desk as the example, though the pattern is general: a shop with order updates, a game with match results, a marketplace with listings. The desk wants paid channels where its analysts post trades and members discuss each one underneath, inside its own app, with each trade one tap away from the trade screen.

### Set it up once

1. **Make the owner key and the spaces** on a trusted machine: a feed space for posts, and a lobby space where everyone talks.
2. **Shape the feed's roster** with the owner's key: a Commenter role (invite, comment) as the newcomer role; the analysts as Members. The dashboard does this with "Leaders post, everyone comments".
3. **Make the desk's server key an admin** with the owner's key, then put the owner's key away.
4. **Run a keeper** for each space on the server, so newcomers always find the roster and the history.

### Post each trade as a card

When an analyst opens a position, the server posts it with a card:

```
await chat.send('New position', { embeds: [{
  kind: 'trade',
  title: 'Long BTC-PERP',
  link: 'https://trade.example.com/t/42',       // a link the app claims
  color: '#22aa66',
  fields:  [{ name: 'Entry', value: '64,200' }, { name: 'Stop', value: '63,100' }],
  actions: [{ label: 'Open trade', id: 'open',
              link: 'https://trade.example.com/t/42/open' }],
  data: { trade: 42 },                          // for the app's own screens
}]});
```

An analyst can post from the desk's own interface too, if the desk gives each analyst a key of their own and a Member role; posting "on behalf of" an analyst from the server key works as well, under the analyst's display name, but every reader will see the server's id as the writer.

### Open it in place

Inside the desk's web app, the feed is the web component in `feed` mode, and the page cancels `uplink-embed` for cards of kind `trade`, opening its own trade screen from the card's data and the button's id. Members using the Uplink app see the same cards; a tap there hands the `https://` link to the system, which opens the desk's mobile app where it is installed (it claims the link as a universal link or App Link) and its website where it is not.

```
  card tapped
     |
     +-- inside the desk's web app ---> uplink-embed, preventDefault
     |                                   -> trade screen, from kind + data
     |
     +-- in the Uplink app ------------> system opens the https link
                                         -> desk's mobile app if installed
                                         -> desk's site otherwise
```

> **Key idea.** Kind and data are for your screens; the link is for everywhere else. Design cards so the link alone is a good experience, and the data makes it better where your code is in control.

> **Not yet.** Until the Uplink app learns the `comment` permission, members commenting from the app cannot write in a feed, and their comments are dropped by the app. Commenting works between the web component and the SDK libraries today.

### What the trading desk does not get

It is worth being plain about the limits. Everyone with a space's link can read it, so a paid channel's privacy rests on keeping its link to paying members; once shared, it cannot be withdrawn, only replaced with a new space. Uplink also has paid circles enforced on chain, which Part Six covers; the SDK does not reach circles yet.

## Example 3: keeping a space

A space with no one in it is still readable from the relay's kept packets, but its roster can scroll out of them and history requests go unanswered. A keeper is a long-running participant that:

1. connects, opens the space, waits for the history to settle, and announces the roster;
2. answers newcomers' history requests, as any member present does;
3. says the same signed roster again after every 150 messages, edits or deletions, or every six hours;
4. reconnects when the connection drops, waiting 1 second, then doubling up to 60.

```
UPLINK_KEY=... UPLINK_SPACE=... uplink keep
```

The SDK's guide to a global chat includes a service unit for running it under the system's service manager.[^2]

> **Tip.** Any member's key can run a keeper, since re-announcing the same signed roster needs no standing. Only the owner or an admin can change the roster, though, so a keeper that also moderates runs under the bot's admin key.

## How the libraries are kept honest

Four libraries written natively in four languages will drift unless something stops them. The SDK uses three layers of checks.

### 1. Test vectors

A single file of fixed inputs and exact outputs, written by the Rust core from constant seeds so it comes out the same every time. Every library has a test that reads it and must reproduce it byte for byte.

| Vector | What it pins |
|---|---|
| Keys and ids | Two fixed secrets, their public keys and ids |
| Conversation key | The ECDH and HKDF-SHA256 key two installs share |
| Derived key | One HMAC-SHA256 derivation under a label |
| Signature | A deterministic ECDSA signature over fixed bytes |
| Sign-in | The v1 and v2 messages a hub sign-in signs |
| Space | A fixed space's link, rooms, tokens, key and read-only room |
| Seal | A fixed message sealed under a fixed nonce, including non-ASCII text |
| Roster | A signed roster with a ban and an admin grant |
| Comment | A feed's roster, what each kind of member may write, and which of six messages every library must accept or drop |
| Embeds | Cards as written and as every reader must read them, including what must be cut or left off |

> **Why it's built this way.** Vectors make a protocol a document, not an implementation. A fifth library, or a re-implementation inside another product, has a precise target to hit.

### 2. Live tests against a real relay

With a relay running locally, each library's live tests run end to end: two installs talk in a space, a latecomer catches up on history, a ban holds, and the TypeScript, Go and Dart libraries each hear messages written by the Rust core. The web component's browser test drives a real Chrome: the dashboard makes a space, two visitors talk, reply, edit and delete while the owner sets who writes, bans and posts; a card's clicks reach the page; and in a feed a leader posts while a newcomer may only comment.

### 3. The app and the docs

The vectors were checked against the Uplink app's own code when they were made, signatures included, and the app's reading of cards is held to the SDK's card vectors in the app's own tests.[^3] Every example in the developer docs is a piece of a file that is compiled against the libraries before the docs are published, so what a developer copies builds.

## Shipped and planned

| Area | State |
|---|---|
| Core protocol in Rust: identity, hub sign-in, rooms, a space's seed to room, token and key, its chat and roles | Shipped |
| Test vectors shared by every language, checked against the app's own | Shipped |
| Headless libraries for Rust, TypeScript, Go and Dart, each held to the vectors and to the Rust core on a live relay | Shipped |
| Global chat: a space owned by a platform's key, with signed roles for moderators, plus the command line's keeper | Shipped |
| Web component and dashboard, hosted at satellite.im/sdk | Shipped |
| Cards in messages, in every library, the web component and the app | Shipped |
| Leader's feed (`comment` permission, `feed` mode) | Shipped in the SDK and web component; not yet understood by the app |
| API documentation with examples in each language | Shipped, growing with each feature |
| A circle's spaces as one object, opened from its invite | Planned |
| UI kits for Flutter, React Native, iOS and Android that match the app | Planned |
| Calls, files and direct messages | Planned |
| Releases on npm, crates.io and pub.dev, and a tagged Go module | Planned; today each library is added from the repository |
| All of the app's major features through the APIs | Planned |

> **Not yet.** The repository describes itself as early work built in the open. Version numbers are 0.1.0, and public names may still change; the docs' build checks every example against the libraries precisely so that such changes are caught.

## In short

- A deployment is the owner's key kept offline, a server key made admin that posts and keeps, and users' own keys in their browsers or the app, all talking to the relay directly.
- A bot is four steps: load a key, connect, open the space, react to events. The command line does it with no code.
- To embed a community with cards, post cards with both a link your app claims and data for your own screens, and cancel `uplink-embed` where your page is in control.
- Libraries stay in agreement through shared test vectors, live tests on a real relay (including a browser test), and docs whose examples are compiled.
- Spaces, chat, roles, cards and the web pieces have shipped; circles, UI kits, calls, files, direct messages and published packages are still to come.

[^1]: The SDK's docs show each example in all four languages, with a picker; the guide "A global chat for your platform" walks through this bot in full.
[^2]: The same guide covers why a keeper matters in a busy space.
[^3]: The SDK's vectors note names a test in the app that checks the whole vectors file; at the time of writing, the app's tests include the card vectors but that whole-file test was not found in the app's repository.
