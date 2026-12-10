# Chat on a web page

> One tag puts a space's chat on any page, as a global chat or a live chat beside a stream, with no build step.

One tag puts a space's chat on any web page: your site's global chat, a live chat beside a stream or an event, a corner for questions. It is the TypeScript library with a face, so a message is sealed in the browser it is written in and opened in the others; the relay carries it and can't read it. People in the Uplink app who have the link are in the same chat.

## Add it to a page

```
<script src="https://satellite.im/sdk/uplink-chat.js" defer></script>
<uplink-chat space="https://satellite.im/join/#…"></uplink-chat>
```

That is all: no build step and no server of your own. `space` is a space's link. [The dashboard](https://uplinkmessenger.com/docs/sdk/dashboard/) makes one and gives you these two lines with it filled in; [`uplink new`](https://uplinkmessenger.com/docs/sdk/cli/) or [the library](https://uplinkmessenger.com/docs/sdk/spaces/) make one too.

The chat is 480 pixels tall unless you give it a height, and fills whatever height it is given:

```
uplink-chat { height: 70vh; }
```

## Visitors

The first time someone opens the page, their browser makes them a key and keeps it in your site's storage, so they come back as the same person. They pick a name before they first write, and can change it from the chat. Each site's visitors have their own key: the same person on two sites is two people.

The link is in the page, so anyone who can read the page can read the chat. That is what a site's chat is for. For anything private, use a space whose link you don't publish.

A space where [only people given a role may write](https://uplinkmessenger.com/docs/sdk/moderation/#newcomers) shows newcomers the chat and tells them they can read along.

## Attributes

| Attribute | What |
| --- | --- |
| `space` | The space's link. Required. |
| `name` | A name to write under, for a page that knows who its visitor is. Leaves out the step where they pick one. |
| `hub` | A relay's hub, `wss://…/hub`, where it isn't the one the link names or Uplink's own. |
| `mode` | `chat`, the default, or `live`: one line a message, as beside a stream. |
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
| `uplink-error` | The chat could not open, or the connection was lost. `{ error }`, words to show or log. |

`chat.chat` is the [SpaceChat](https://uplinkmessenger.com/docs/sdk/chat/) the element opened, once it is open, for a page that wants more than the element shows: the roster, threads, who is typing.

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

Role colours set in the space show on names, and owners, admins and moderators carry a tag beside theirs.

## With a bundler, or on your own server

The element is `web/` in [the SDK's repository](https://github.com/UplinkMessenger/uplink-sdk). Until it is on npm, build it there: `npm install` and `npm run build` give `dist/uplink-chat.js` for a script tag, which you can serve from your own site instead of satellite.im, and `dist/uplink-chat.mjs`, where `import '@satellite-im/uplink-chat'` defines the element and hands you `UplinkChat` and `Keys`.

---

This page on the web: https://uplinkmessenger.com/docs/sdk/web/
