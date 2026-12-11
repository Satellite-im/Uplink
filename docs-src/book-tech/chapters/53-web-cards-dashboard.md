# 19. On a page: the web component, cards and the dashboard

The libraries are for programs. Most communities, though, live on web pages and inside other apps. This chapter covers the three pieces built for that: a web component that puts a space's chat on any page with one tag, cards that let an app put its own things (a trade, an order, a match) into messages, and a static dashboard for whoever runs the space.

## The shape of it

```
   your web page                                         Uplink app
  +--------------------------------------+               (phones, computers)
  |  <uplink-chat space="...link...">     |                      ^
  |  +--------------------------------+  |                      |
  |  | shadow DOM: list, threads,     |  |                      |
  |  | composer, cards                |  |                      |
  |  +--------------------------------+  |                      |
  |  | TypeScript library:            |  |                      |
  |  |  visitor's key (site storage)  |  |                      |
  |  |  seal / open with space key    |  |                      |
  |  |  check the signed roster       |  |                      |
  |  +---------------+----------------+  |                      |
  +------------------|-------------------+                      |
                     | WebSocket: sealed packets only           |
                     v                                          |
              relay's hub  <------- same room, same key --------+
```

> **Architecture.** The web component is the TypeScript library with a face. It is not a client for some Uplink web API: each visitor's browser is a full participant in the space, holding its own key, sealing and opening every message itself, and checking every roster. People in the Uplink app who have the same link are in the same chat.

## The web component

### Two lines

```
<script src="https://satellite.im/sdk/uplink-chat.js" defer></script>
<uplink-chat space="https://satellite.im/join/#..."></uplink-chat>
```

The element draws itself inside a shadow DOM, so the page's styles do not leak in, and fills whatever height the page gives it. A bundler can import it as a package instead of using the hosted script.

### Attributes

| Attribute | Meaning |
|---|---|
| `space` | The space's link. Required |
| `name` | A name to write under, for a page that already knows its visitor. Skips the step where they pick one |
| `hub` | A relay's hub, where it is not the one the link names or Uplink's own |
| `mode` | `chat` (the default); `feed`, each message a post with its comments a click away; `live`, one line a message, as beside a stream |
| `theme` | `auto` (follow the visitor's system, the default), `dark` or `light` |
| `header` | `off` leaves out the bar with the space's name, who is here and "Open in Uplink" |

Every colour, the corner radii and the font are custom properties the page can set, and role colours from the roster show on names, with owners, admins and moderators tagged.

### Events

| Event | When | Carries |
|---|---|---|
| `uplink-ready` | Signed in and the chat is open | The visitor's id and the space's name |
| `uplink-message` | A message arrives, new or caught up | The message |
| `uplink-error` | Connecting or sending failed | What went wrong |
| `uplink-embed` | A card, or one of its buttons, is clicked | The message, the card, its index, the button (or none) and the link that would open |

From script, a page can also send as the visitor, hand in a key of its own, reach the underlying chat object for anything else the library can do, or reconnect.

### Where the sealing happens

Everything cryptographic runs in the visitor's browser:

1. **The key.** The first time a visitor comes, their browser generates a P-256 key and keeps its secret in that site's local storage, so they come back as the same person. That is what makes a ban hold on them and keeps their messages theirs to edit.
2. **Signing in.** The browser signs the hub's challenge with that key, under a device name made from the site's host and a short random mark for the tab.
3. **Sealing.** Each message is sealed with the space's key, derived from the link in the page, before it leaves the browser. Messages from others are opened in the browser.
4. **The roster.** The browser checks every roster's signatures against the owner in the link, and saves the newest signed one in local storage as a head start for next time.

> **Tip.** A site with its own accounts can hand the element the key each user should write as, instead of letting the browser make one. Keep those keys per user, on the user's side; a server holding everyone's keys can write as anyone.

> **Careful.** The link is in the page, so anyone who can read the page can read the chat. That is what a public site chat is for. Also remember who you are trusting: the sealing is only as good as the script doing it. A page loading the hosted script trusts whoever serves it; a page that wants to be sure serves its own build. And a key kept in a site's local storage can be read by any script running on that site.

### What a visitor sees

Before first writing, a visitor picks a name (up to 40 characters), unless the page gave one. Threads open over the list with a way back, in every mode but `live`. In a feed every message is a post and its thread is its comments; someone who may only comment sees "Open a post's comments to join in" in place of the box. Up to 300 messages are drawn at first, with "Show earlier" for more. If the connection drops the element retries, waiting longer each time up to 30 seconds; if it was replaced by the same key elsewhere (close code 4409), it stops and says so; if the visitor is removed or banned, it says that.

## Cards in messages

A **card** is something an app puts under a message: a trade, an order, a match, a listing. It has a title, a few lines, facts in a row, buttons, an accent colour, a link, and data of the app's own. A trading desk's channel posts a trade as a card, and a tap opens that trade in the trading app; a shop posts an order; a game posts a match.

### What a card holds

```
  +--- accent -------------------------------------------+
  |  trade.example                (the link's host)       |
  |  Long BTC-PERP                (title)                 |
  |  Swing entry on the 4h retest (words)                 |
  |                                                       |
  |  Entry      Stop       Target (facts: name, value)    |
  |  64,200     63,100     66,000                         |
  |                                                       |
  |  [ Open trade ]  [ Chart ]    (buttons)               |
  |  Pro signals                  (footer)                |
  +-------------------------------------------------------+
     + the app's own data, sealed with it, never shown
```

| Part | Rule |
|---|---|
| Kind | The app's own word for what it is: lowercase letters, digits and `_ . -`, starting with a letter or digit, 32 at most. Anything else reads as `card` |
| Title | 120 characters at most |
| Words | 1,000 characters at most |
| Footer | 120 characters at most |
| Link | `https://` only, 1,024 characters at most, no spaces or control characters |
| Accent | `#rrggbb` |
| Facts | Up to **8**, each a name (40 characters) and a value (200). A fact with no value is left off |
| Buttons | Up to **3**, each a label (40 characters) and an `https://` link, an id the app acts on (letters, digits and `_ . : -`, 64 at most), or both |
| Data | A JSON object of **2,048 bytes** at most, written compactly, read back exactly as sent |
| A message | Up to **4** cards; with cards the words may be empty |

A card needs at least a title, words, a fact or a link to count. Text is trimmed and cut where too long, as a message's is.

> **Key idea.** Nothing on a card can start a program on the reader's device by itself. Links are `https://` only and handed to the system; there are no custom URL schemes, no scripts and no markup. An app's own data rides along sealed, but the reader's app never interprets it.

### Strict on the way out, forgiving on the way in

Every library and the app read a card by the same rules, and the test vectors pin them. Writers are held to a stricter standard than readers:

- **Sending**, a library refuses anything a reader would silently drop (a link that is not `https://`, a colour that is not `#rrggbb`, a button with neither link nor id, data too large, a bad kind) with a reason, so the developer hears of it rather than readers quietly seeing less. A message too big for one packet is refused too.
- **Reading**, a device keeps what is valid and leaves off the rest: the first 8 facts with values, the first 3 buttons with a label and a link or id, the first 4 cards that read as cards.

There is also a check-only call, for a server that builds cards from what a person typed.

### Readers that don't know cards

A message with cards carries its words in a separate field, and puts in its ordinary text field one line per card (its title or kind, and its link) followed by the words. An older build of the app, which knows nothing of cards, shows those lines.

```
  message
    id, time, writer's name           as any message
    text      "Long BTC-PERP · https://trade.example/t/42
               New position"          what an older reader shows
    words     "New position"          what a newer reader shows
    cards     [ card, ... ]           up to 4
```

> **Why it's built this way.** Putting cards beside, not instead of, a readable fallback means a space never splits into readers who can and cannot follow it. The cost is a few duplicated bytes per message.

### Opening the thing in your app

How a click is handled depends on where the card is drawn.

| Where | A click on the card | A click on a button |
|---|---|---|
| Web component, nothing intercepting | Opens the card's link in a new tab | Opens the button's link, if it has one |
| Web component, page calls `preventDefault()` on `uplink-embed` | Nothing opens; the page acts, from the card's kind and data | The same, with the button (and its id) in the event |
| The Uplink app | Hands the link to the system | Hands the button's link to the system. A button with only an id is not drawn |

On the web, a page embedding the chat inside its own app cancels the event and opens the trade in place:

```
chat.addEventListener('uplink-embed', (e) => {
  const { embed, action } = e.detail;      // action: the button, or null
  if (embed.kind === 'trade') {
    e.preventDefault();                    // keep the link shut
    openTrade(embed.data.trade, action?.id);
  }
});
```

A page can also draw cards its own way: a render hook is called for each card and returns something to show in its place, or nothing to leave the card to the chat.

In the Uplink app, the card is drawn under the message's words in a circle's channel, in a space's bubbles and in a chat drawn in an era's look, with the accent down its leading edge and the link's host above the title. A press hands the `https://` link to the operating system, which opens whichever app claims it: a universal link on iPhone and Mac, an App Link on Android. So the way to make a card open your app from inside Uplink is to give it a link your app claims; where your app is not installed, the same link opens your site.

> **Tip.** Use both kinds of button. An id is for your own page, where the web component hands it to you; a link is what works everywhere else, including the Uplink app. A button with both does the right thing in each place.

> **Note.** In the app, a message carries cards only alongside plain words: never with files, a sticker or a poll. The app's reading of cards is held to the SDK's own test vectors, copied into the app's tests.

### Sending one from the command line

The command line takes a card as JSON with the long field names, up to four times, and writes cards back the same way when it tails a chat:

```
uplink send "New position" \
  --embed '{"kind":"trade","title":"Long BTC-PERP","data":{"trade":42}}'
```

## The dashboard

The dashboard is a static web page for looking after a space from a browser, hosted at satellite.im/sdk/admin and also buildable to serve from anywhere.[^1]

### What it does

1. **Make a space.** It generates a new owner key and a space that key owns, and shows both: the link for your pages and the key to keep.
2. **Open a space** with its link and the owner's key or an admin's. Another key opens it too, but can only read and write, and the dashboard says so.
3. **Put it on your site**: the two lines for a page, with the layout and theme chosen.
4. **Who can write**, one of three choices, each a signed roster change:

| Choice | Roster change |
|---|---|
| Everyone | Newcomers are Members |
| Leaders post, everyone comments | A Commenter role (invite, comment) becomes the newcomer role |
| Only people given a role | A Viewer role (invite only) becomes the newcomer role; newcomers read along |

5. **People**: who is here, who holds a role and who wrote lately, with role, remove, ban and (for spaces with calls) mute. Someone absent can be given a role or banned by id. The banned have a list of their own, to unban.
6. **Messages**: write as the team under a chosen name, and delete any of the newest for everyone.

### Where the key goes

The page has no server. The key is held in the tab's memory while it is open, signs in to the relay and signs rosters in the browser, and is sent nowhere. A key is open in one dashboard at a time: open it in a second tab and the first lets go and says why, because the second connection replaces the first on the hub.[^2]

> **Careful.** Copy the owner's key somewhere safe, such as a password manager, before leaving the page that made it. Whoever holds it owns the space, and nobody can give it back.

## In short

- The web component is the TypeScript library with a face: each visitor's browser holds its own key, seals and opens every message, and checks the roster.
- Its attributes are `space`, `name`, `hub`, `mode` (chat, feed, live), `theme` and `header`; its events are `uplink-ready`, `uplink-message`, `uplink-error` and `uplink-embed`.
- A card is up to 8 facts, 3 buttons, an `https://` link and 2,048 bytes of the app's data; a message holds up to 4, with a text fallback for older readers.
- On a page, cancel `uplink-embed` to open the thing in place; in the Uplink app, a card opens through a link your app claims.
- The dashboard is a serverless page that makes and runs a space with the owner's or an admin's key, held only in the tab.

[^1]: The dashboard is two static files. The SDK's docs have a page for it ("The dashboard"), though at the time of writing that page lists two of the three choices for who can write; the dashboard itself also offers "Leaders post, everyone comments".
[^2]: The dashboard signs in under its own device name, so it replaces another dashboard tab with the same key, not a bot running elsewhere under that key.
