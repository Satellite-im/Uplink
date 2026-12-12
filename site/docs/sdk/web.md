# Chat on a web page

> One tag puts a space's chat on any page, as a global chat, a leader's feed with comments, or a live chat beside a stream, with no build step.

One tag puts a space's chat on any web page: your site's global chat, a live chat beside a stream or an event, a corner for questions. It is the TypeScript library with a face, so a message is sealed in the browser it is written in and opened in the others; the relay carries it and can't read it. People in the Uplink app who have the link are in the same chat.

## Add it to a page

```
<script src="https://satellite.im/sdk/uplink-chat-0.1.0-09a5c493923f.js" integrity="sha384-EhJrR/YAAi1Z6/36n27Of7JUon0diLLDw9VdXf6m3OSAV14/eMuzJ6SY9WAHsk/F" crossorigin="anonymous" defer></script>
<uplink-chat space="https://satellite.im/join/#…"></uplink-chat>
```

The first line names one version of the script and its hash, so a visitor's browser runs that file or nothing: whoever could change what satellite.im serves could still change nothing on your page. To move to a newer version, take the lines from here again. `https://satellite.im/sdk/uplink-chat.js`, with no hash, is always the newest, and leaves your page trusting whoever can change that file.

That is all: no build step and no server of your own. `space` is a space's link. [The dashboard](https://uplinkmessenger.com/docs/sdk/dashboard/) makes one and gives you these two lines with it filled in; [`uplink new`](https://uplinkmessenger.com/docs/sdk/cli/) or [the library](https://uplinkmessenger.com/docs/sdk/spaces/) make one too.

The chat is 480 pixels tall unless you give it a height, and fills whatever height it is given:

```
uplink-chat { height: 70vh; }
```

## Visitors

The first time someone opens the page, their browser makes them a key and keeps it in your site's storage, so they come back as the same person. They pick a name before they first write, and can change it from the chat. Each site's visitors have their own key: the same person on two sites is two people.

The browser also keeps who runs the chat, as the owner or an admin last signed it, so somebody since removed can't pass themselves off as an admin to a visitor who comes back. A first visit, or one after the site's storage was cleared, has nothing to hold it against: until the visitor hears the owner's latest word, somebody who was an admin once can look like one still and, in that visitor's browser, hide messages or shut them out. They can't write as the owner.

The owner and the moderators can take a visitor's message away from the Uplink app or Uplink Admin too. Those don't sign a deletion yet, so the chat takes the relay's word for who sent it: a dishonest relay could use that to hide visitors' messages from the people reading through it, also ones already on the screen. It can't change what anyone wrote, write in their name, or hide what the owner, the admins and the moderators signed. In a feed, a leader's signed posts are out of its reach too where their role may manage messages or is of rank 20 or more.

The link is in the page, so anyone who can read the page can read the chat. That is what a site's chat is for. For anything private, use a space whose link you don't publish.

A space where [only people given a role may write](https://uplinkmessenger.com/docs/sdk/moderation/#newcomers) shows newcomers the chat and tells them they can read along. One where [newcomers may only comment](https://uplinkmessenger.com/docs/sdk/moderation/#feed) tells them to open a post's comments to join in.

## Attributes

| Attribute | What |
| --- | --- |
| `space` | The space's link. Required. |
| `name` | A name to write under, for a page that knows who its visitor is. Leaves out the step where they pick one. |
| `hub` | A relay's hub, `wss://…/hub`, where it isn't the one the link names or Uplink's own. |
| `mode` | `chat`, the default; `feed`: each message a post, with its comments a click away ([A feed](https://uplinkmessenger.com/docs/sdk/web/#feed)); or `live`: one line a message, as beside a stream. |
| `theme` | `auto`, the default, follows the visitor's system; `dark` or `light` keep to one. |
| `header` | `off` leaves out the bar with the space's name, who is here and Open in Uplink. |

Change `space`, `name`, `hub` or `mode` from script and the chat follows.

## From script

```
const chat = document.querySelector('uplink-chat');
chat.addEventListener('uplink-ready', (e) => console.log('in as', e.detail.id));
chat.addEventListener('uplink-message', (e) => show(e.detail.message));
chat.addEventListener('uplink-error', (e) => console.warn(e.detail.error));

await chat.send('hello');   // writes as this visitor
chat.reconnect();
```

| Event | When, and its detail |
| --- | --- |
| `uplink-ready` | The chat is open. `{ id, space }`: the visitor's id and the space's name. |
| `uplink-message` | A new message from someone else (`send` hands back the visitor's own). `{ message }`, a [Message](https://uplinkmessenger.com/docs/sdk/chat/#message). |
| `uplink-embed` | A card in a message, or one of its buttons, was clicked. `{ message, embed, index, action, link }`: the message, the card, which of its cards, the button (or `null`) and the link it would open. Cancelable: `preventDefault()` keeps the link shut ([Cards](https://uplinkmessenger.com/docs/sdk/web/#cards)). |
| `uplink-error` | The chat could not open, or the connection was lost. `{ error }`, words to show or log. |

`chat.chat` is the [SpaceChat](https://uplinkmessenger.com/docs/sdk/chat/) the element opened, once it is open, for a page that wants more than the element shows: the roster, threads, who is typing.

## A feed, and a room beside it

With `mode="feed"` each message is a post, in a card of its own, with its comments counted under it; a click opens them over the list, with a way back. Where the space's newcomers have [`comment`](https://uplinkmessenger.com/docs/sdk/moderation/#feed) and its leaders Member, leaders post and everyone else comments. In `chat` a message's thread opens the same way, from Reply in thread.

```
<uplink-chat space="https://satellite.im/join/#…" mode="feed"></uplink-chat>   <!-- the leaders' feed -->
<uplink-chat space="https://satellite.im/join/#…"></uplink-chat>               <!-- another space: the room anyone writes in -->

await chat.send('In with you.', { thread: post.id });   // from script: a comment under a post
```

## Cards

Messages with [cards](https://uplinkmessenger.com/docs/sdk/embeds/) show them under their words: title, facts, buttons and footer, with the card's colour down its edge. A click fires `uplink-embed`; where the page doesn't call `preventDefault()`, the card's or button's link opens in a new tab. An app with the chat inside it takes the click and opens the trade itself:

```
chat.addEventListener('uplink-embed', (e) => {
  if (e.detail.embed.kind !== 'trade') return;
  e.preventDefault();
  openTrade(e.detail.embed.data.trade, e.detail.action?.id);
});

// The visitor can send one too:
await chat.send('New position', { embeds: [{ kind: 'trade', title: 'Long BTC-PERP', data: { trade: 42 } }] });

// Your own drawing: a node in the card's place, or null to leave it to the chat. Clicks in it are yours.
chat.renderEmbed = (embed, message, index) => (embed.kind === 'trade' ? tradeCard(embed.data) : null);
```

## Your own accounts

A site with its own sign-in can have each person write as the same key wherever they sign in, rather than one key in each browser. Keep a key for each account on your server, and hand it to the element, before or after `space`:

```
chat.keys = UplinkChat.Keys.fromHex(keyFromYourServer);  // or the hex as it is
chat.setAttribute('name', account.displayName);
```

Whoever has a key writes as it, so send it only to the person it belongs to, over your own signed-in connection.

## Look

It has Uplink's own look, light or dark. Each colour, the corners and the font can be set on the element:

```
uplink-chat {
  --uplink-bg: #fff; --uplink-panel: #f5f5f2; --uplink-panel-2: #ecece8;
  --uplink-mist: rgba(5,5,7,.05);
  --uplink-ink: #050507; --uplink-ink-2: rgba(5,5,7,.74); --uplink-ink-3: rgba(5,5,7,.52);
  --uplink-line: rgba(5,5,7,.13); --uplink-line-2: rgba(5,5,7,.24);
  --uplink-accent: #050507; --uplink-on-accent: #fff; --uplink-danger: #c8372c;
  --uplink-radius: 10px; --uplink-radius-sm: 6px; --uplink-font: system-ui, sans-serif;
}
```

Role colours set in the space show on names, and owners, admins and moderators carry a tag beside theirs. On a message its writer didn't sign, as the Uplink app's aren't yet, the tag reads *Owner · unverified*: who wrote it is then the relay's word.

## With a bundler, or on your own server

The element is `web/` in [the SDK's repository](https://github.com/UplinkMessenger/uplink-sdk). Until it is on npm, build it there: `npm install` and `npm run build` give `dist/uplink-chat.js` for a script tag, which you can serve from your own site instead of satellite.im, and `dist/uplink-chat.mjs`, where `import '@satellite-im/uplink-chat'` defines the element and hands you `UplinkChat` and `Keys`.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/web/
