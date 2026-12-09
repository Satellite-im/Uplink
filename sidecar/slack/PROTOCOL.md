# Uplink's Slack helper: the protocol

The protocol is the one all of Uplink's account helpers share: [../ACCOUNT_HELPERS.md](../ACCOUNT_HELPERS.md).
This file says only what is Slack's own.

Run: `slack-sidecar --dir <folder>`. The folder holds `sessions.json` (mode 0600), `slack.log` and `avatars/`.

## Signing in

`sign_in`'s `cookies` needs, from a browser with the workspace open at app.slack.com:

- `d`: the cookie that is the browser's sign-in to Slack (`xoxd-…`). As the browser shows it (escaped, `%2F`) or not.
- `token`: not a cookie. The token the website's page holds for the workspace (`xoxc-…`), sent with every request
  Slack's website makes (it is in the `token` field of its requests to `/api/`, and in the page's local storage under
  `localConfig_v2`). Given beside the cookies under this name.

Any other slack.com cookies given (`d-s`, `b`, `lc`…) are passed along as the browser would send them. A missing one
of the two is an error naming it, as is a token that is not a browser session's (`xoxc-`) or a `d` that is not Slack's
sign-in (`xoxd-`). The session is the one workspace the token is for; a token copied with another workspace open is
that workspace. `unlink` forgets the session here and does not sign out at Slack, which would sign the browser out too.

## Workspaces

One helper holds any number of workspaces, each its own sign-in with its own live stream, kept in the order they were
signed in to.

- `sign_in` signs in to the token's workspace. A workspace not signed in to yet is added, and the others keep running;
  one signed in to already is signed in again in its place. The answer and the `linked` event carry, beside `me`,
  `name` and `handle`: `team` (the workspace's id), `team_name` and `team_domain`.
- `status`: `linked` is true where any workspace is signed in to, `connected` where any stream is up; `me`, `name`
  and `handle` are the first workspace's; `workspaces` lists every one as the `workspaces` op does (its `icon` as far
  as it is fetched already: null until it is).
- `unlink` with `team` forgets that workspace alone (its stream closed, its sign-in removed from `sessions.json`; its
  pictures may stay); without it, every workspace and everything kept.
- `unlinked` (Slack ended a session) carries `team`: only that workspace is let go, the others go on.
- An op that names a chat (`history`, `send`, `send_media`, `read`, `react`, `delete`, `channel_members`, `join`,
  `leave`, `topic`, `purpose`, `edit`, `thread`, `pins`, `pin`, `typing`) is done in the workspace its chat id begins
  with (`T…-C…`); a bare channel id is the first workspace's. A chat of a workspace not signed in to is an error.
- An op that names no chat (`chats`, `who`, `people`, `open`, `channels`, `create_channel`, `search`, `profile`,
  `emoji`, `presence`) takes an optional `team`, the first workspace without one; a `team` not signed in to is an
  error. `chats` without `team` gives every workspace's chats, the first workspace's first. `download` goes by the
  workspace its file's address names, else `team`, else the first.
- `connected` is said when the first stream comes up, `disconnected` when the last goes down.
- `sessions.json` is a list of the sessions, mode 0600, written whole. A `session.json` left by a helper of one
  workspace is read into `sessions.json` once, and removed.

`workspaces` → `[{"id", "name", "domain", "url", "icon", "me", "my_name", "handle", "connected"}]`, one for each
workspace in order: `url` is `https://<domain>.slack.com`, `icon` the workspace's icon (team.info's 132-pixel one) as a
file under `avatars/`, fetched once a run (null where the workspace has none), `me`, `my_name` and `handle` who the
person is there, `connected` whether its stream is up.

## Ids

All strings:

- a chat: `<team>-<channel>`, the workspace's id and Slack's id of the channel, DM or group DM: `T0123ABCD-C0456EFGH`,
  `T0123ABCD-D0789IJKL`. A bare channel id is taken in requests too.
- a message: Slack's own id for it in its channel, its time: `1700000000.000100`.
- a person: Slack's user id (`U…` or `W…`), or for an app that posts without a user its bot id (`B…`). `me` is the
  person's own user id, so it equals the `from` of their own messages.
- `handle` is the member's Slack username, `name` the display name they chose (else their full name).

## Where Slack differs

- `chats`: the 20 with the newest messages, newest first, of each workspace. A channel's `title` is `#name`; a DM's is
  the other person's name; a group DM's the others' names. `group` is false only for a DM between two (a DM with
  yourself included).
- `chat` (in `chats` and the `chat` event) carries Slack's own beside the shared fields: `team` (the workspace's id),
  `kind` (`channel`, `private` for a private channel, `dm`, `group` for a group DM), `name` (a channel's name without
  `#`; "" for a DM or group DM), `topic` and `purpose` ("" where none), `archived`, `member` (the person is in it) and
  `mentions` (their unread mentions there, a count).
- `history`: `before` is a message id; `before_ts` is taken and not needed (the id is the time). Pages are of 20, and
  `more` is Slack's own. The replies of threads begun on the page come with it (README.md, Threads).
- `send`: `quote` posts into the quoted message's thread; only its `id` is needed. Slack's live stream says your own
  sent message back as a `message` event with the same id. Words are sent as written (`<`, `>`, `&` are not markup).
- `send_media`: `text` is the words shared with the file; a `quote` puts it in that thread too.
- `read`: marks the chat read up to `upto`, or up to its newest message without one.
- `react`: `emoji` is an emoji, or a workspace emoji's `:name:`. Reactions come as emoji, or `:name:` for a workspace's
  own.
- `delete`: your own message, for everyone (Slack lets an admin delete others').
- `message`: `media[].pointer` is `{"file", "url", "kind"}` (`kind`: image, video, audio, file); `download` fetches it
  with the session, and asks Slack for a fresh address where the given one no longer works. A file kept outside Slack
  (a linked document) is its address in the words instead. `reactions` are given in `history`.
- `message` (in events, `history` and every list of messages below) carries Slack's own beside the shared fields:
  `thread` (for a reply in a thread, the id of the thread's first message; absent otherwise), and on a thread's first
  message `replies` (Slack's count of its replies), `reply_users` (up to 5 of who wrote them) and `last_reply` (the
  newest one's time, ms), each absent where there are none; `edited` (bool: its words were changed); `pinned` (bool,
  as far as Slack says in that answer: always true in `pins`, false where not said); `mentions` (the people its words
  name, by id; empty for none). `quote` is unchanged: a reply still quotes its thread's first message.
- `edited`: said when a message's words change (Slack also changes messages for a reply's count or a link's preview;
  those are not said). `deleted`: taken back, or a thread's first message deleted.
- `receipt`: only the person's own (`from` is `me`), read in Slack's own app; `id` is the message read up to.
- `name`: said for people met in messages and when someone changes their profile.
- `who`: answers for anyone in the workspace by id, asked of Slack.
- `people`: the workspace's members whose name or username has `query` in it (all for none), by name, 50 at most; no
  apps, nobody removed, not the person. Listed by users.list once every ten minutes (the first 1000 members), not at
  every asking. `avatar` is null: `who` gives one person's. `open`: the DM with `who` (conversations.open), made where
  there is none; nothing is sent. Neither has been tried against Slack itself.
- `avatar`: files under `avatars/`, named by a hash of the person and the picture's address; Slack's picture addresses
  need no session.

## Slack's own ops

Each is answered as the shared ones are, `{"id", "ok", "result"}` or an error in words. Other helpers answer them with
an error.

| op | fields | result |
| --- | --- | --- |
| `workspaces` | | as above |
| `channels` | `team`, optional `all` (bool) | `[{"id": <chat id>, "name", "topic", "purpose", "private", "archived", "member", "members": <count>, "created": <ms>, "unread", "mentions", "last": <ms or 0>}]`: the workspace's public channels and the private ones the person is in (conversations.list, a thousand a page, five thousand at most), archived ones only with `all`, by name. `member`: the person is in it; `unread` and `mentions` as Slack's sidebar counts them (`unread` as a `chat`'s). Kept two minutes; `join`, `leave`, `create_channel`, `topic`, `purpose` and the stream's changes to channels ask afresh |
| `channel_members` | `to`, optional `cursor` | `{"members": [{"id", "name", "handle", "avatar"}], "next": "<cursor, or empty after the last page>"}`: 200 a page (conversations.members) |
| `join` | `to` | the `chat`, also said as a `chat` event (conversations.join) |
| `leave` | `to` | `null`, and a `left` event (conversations.leave). The stream may say `left` again |
| `create_channel` | `team`, `name`, `private` (bool) | the `chat` of the new channel, also said as a `chat` event (conversations.create). The name is made lower case, without `#`, spaces as dashes; one Slack refuses is an error in words |
| `topic` / `purpose` | `to`, `text` | `null` (conversations.setTopic / setPurpose); the stream says the `chat` again |
| `edit` | `to`, `target`, `text` | `null`: your own message's words changed (chat.update), sent as written as `send` does; the stream says `edited` |
| `thread` | `to`, `target` (a thread's first message, or any reply in it) | `{"messages": [...]}`: the first message and every reply (conversations.replies, a thousand at most), oldest first |
| `pins` | `to` | `{"messages": [...]}`: the chat's pinned messages (pins.list; pinned files are left out), newest first |
| `pin` | `to`, `target`, `remove` (bool) | `null` (pins.add / pins.remove); pinning one pinned already, or unpinning one not pinned, is no error |
| `search` | `team`, `query` (Slack's search words, `in:#channel` and the like included) | `{"messages": [...]}`: the 20 newest messages found (search.messages), newest first, each with `chat` its chat's id. Where Slack does not let the session search, an error saying so |
| `profile` | `who`, optional `team` | `{"id", "name", "handle", "avatar", "title", "status_text", "status_emoji", "tz", "presence", "bot", "admin", "owner", "deleted", "email", "phone"}` (users.info, asked afresh; `presence` from users.getPresence, `active` or `away`, "" where Slack does not say). What Slack does not say is "" or false. For an app's `B…` id: its name and icon, `bot` true |
| `emoji` | `team` | `[{"name", "url", "alias"}]`: the workspace's own emoji (emoji.list), by name. `alias`: for another name of an emoji (`alias:x`), the name it stands for, and `url` that one's picture where it is the workspace's own ("" for a standard emoji); "" otherwise. Kept ten minutes |
| `typing` | `to` | `null`: "typing" said on the workspace's live stream; an error in words while the stream is down |
| `presence` | `who` (a list of ids), optional `team` | `{"<id>": "active" or "away"}`: fifty at most (users.getPresence), those Slack does not say of left out. The stream is asked to say their changes from then on (`presence` events) |
| `active` | `on` | `null`: whether the person is online in the app. While on, every workspace is told their presence is Slack's own (users.setPresence auto) and that they are active (users.setActive) now and every 4 minutes, so Slack shows them online; off, that stops and Slack lets them go away (active.go) |

## Slack's own events

| ev | fields |
| --- | --- |
| `typing` | `chat`, `from`: someone typing in a chat (not the person) |
| `presence` | `id`, `presence` (`active` or `away`): someone subscribed to by `presence` changed, or the person set their own |
| `left` | `chat`: the person is no longer in it (left here or in Slack's own app, or the channel archived or deleted) |
| `cards` | `chat`, `target`, `cards`, `cards_only`: an app rewrote a message's cards (an alert resolved); the new ones in place of the old |

### Cards

A message from an app carries `cards` where its attachments or Block Kit blocks lay out more than its words (cards.go):
each `{"color": "#rrggbb", "pretext", "author", "title", "link", "text", "fields": [{"title", "value", "short"}],
"footer", "ts" (ms), "buttons": [{"text", "url"}]}`, every field optional. Blocks make one card (a header its title,
sections its words and fields, context its footer, buttons with a `url` its buttons; rich text and blocks repeating the
message's text left out), then each attachment one (a link's unfurl none). `cards_only` is true where the message's
`text` is only the attachments' fallback, for a list's preview and not to be shown over the cards. Menus, pickers and
buttons without an address need Slack to answer and are left out.

A `chat` event is said afresh, with its new fields, when a channel is joined, made by the person, renamed, its topic or
purpose changed, or unarchived.

## Not supported

Nothing in the shared protocol is refused outright. What is partial is listed in README.md under "Not yet"; an op the
helper does not know is answered with an error.
