# Uplink's Discord helper: the protocol

The protocol is the one all of Uplink's account helpers share: [../ACCOUNT_HELPERS.md](../ACCOUNT_HELPERS.md).
This file says only what is Discord's own.

Run: `discord-sidecar --dir <folder>`. The folder holds `session.json` and `servers_off.json` (mode 0600),
`discord.log` and `avatars/`.

## Signing in

`sign_in`'s `cookies` must carry `token`: the account's token, from discord.com in a browser signed in to the
account, with or without the quotes the browser's storage shows round it. Real cookies beside it are taken and not
used. The helper connects to Discord's gateway with it; Discord's answer (READY) says whose it is. A missing token,
a bot's token (`Bot …`) or one Discord refuses is an error saying so. `session.json` keeps the token, who it is, and
the "heartbeat session" Discord's website keeps between runs.

## Servers

Each server is a workspace, as Slack's helper gives its workspaces (../slack/PROTOCOL.md, Workspaces), so the app lays
both out alike. One token is every server: there is no signing in to one.

- `workspaces` → `[{"id", "name", "domain", "url", "icon", "me", "my_name", "handle", "connected", "muted",
  "muted_until"}]`: every server the
  person is in, in their own order (READY's `user_settings.guild_positions`, the rest after in READY's order). `domain`
  is always empty; `url` is `https://discord.com/channels/<id>`; `icon` the server's picture as a file under
  `avatars/`, null until fetched (fetched beside the answer, then a `workspaces` event); `my_name` the person's nickname
  there, else their name. `muted` is the server muted as a whole in Discord, `muted_until` when that mute ends
  (milliseconds since 1970; 0 for as long as it is left so).
- `status` carries `workspaces` too, as the op gives it.
- `channels` with `team` (a server's id; the first server without one) → `[{"id", "name", "topic", "purpose",
  "private", "archived", "member", "members", "unread", "mentions", "last", "category", "category_id",
  "category_position", "position", "can_send", "slowmode", "nsfw", "announce", "muted", "muted_until"}]`: its text and
  announcement
  channels the person may see (worked out from READY's roles and the channel's overwrites; shown where that can't be
  worked out), in Discord's order: those in no category first (`category_position` -1), then each category by its
  `category_position`, a category's channels by `position`. `private` is a channel closed to the server's @everyone;
  `member` is always true (Discord has no channels to join) and `all` gives the same list; `purpose`, `archived`
  and `members` are never said. `unread` is 1 where something is new, `mentions` Discord's count of mentions unread.
  `can_send` is whether the person may write there, `slowmode` the seconds between one person's messages, `announce`
  an announcement channel, `muted` the channel, its category, a thread's channel or the server muted in Discord now
  (a mute for a while that has run out is none), `muted_until` when it ends (0 for as long as it is left so; with
  several mutes in force, the last to end).
- A server channel's `chat` event carries `team`, `kind` (`channel`, or `private` as above), `name` (without #),
  `topic`, `category`, `category_id`, `category_position`, `position`, `can_send`, `slowmode`, `nsfw`, `announce`,
  `muted`, `muted_until` and `mentions`, as `channels` says them. A direct message's or group's carries `muted`
  and `muted_until` too, as Discord's settings for direct messages say.
- `muted` (event, with `team`, or none for every server): what is muted changed, in Discord while the helper runs
  (USER_GUILD_SETTINGS_UPDATE) or as a mute for a while ran out. The chats of it the app knows are said again first;
  ask `workspaces` and the server's `channels` again.
- `unlink` with `team` is refused: a server is left in Discord itself.
- `servers_off` with `teams` (server ids) → null: the servers the person left out of Uplink, in place of those said
  before (none: every server in). Nothing of them is passed on from then (no `chat`, `message` or other event, not
  even a message for the person) and they are not subscribed to; `workspaces` still lists them, so they can be
  brought back in, and one brought back is subscribed to again. Kept beside the session, so a
  later start leaves them out from before it connects. The app says them again after each `connected`: a new
  sign-in starts with every server in.
- `workspaces` (event): the servers changed (one joined, left or renamed, or icons fetched): ask `workspaces` again.
- `edit` with `to`, `target` and `text`: the person's own message's words, 2000 characters at most, not none.
- Threads: `channels` lists a server's open threads (not archived or locked) the person may see, each right after its
  channel, with `thread` true, `parent` (its channel's chat id) and `parent_name`; a forum's posts are threads, listed
  in the forum's place (the forum itself holds no messages and is left out). A thread's `chat` event carries the same
  three. `can_send` is Discord's "send messages in threads" in its channel.
- `channel_members` with `to` and `cursor` → `{"members": [person], "next"}`: the people this run has met in the
  server who may see the channel, by name, 100 a page (`next` the cursor of the next page, "" at the end). A person is
  `{"id", "name", "handle", "avatar", "title", "status_text", "status_emoji", "tz", "presence", "bot", "admin",
  "owner", "email", "phone"}`: `title` their highest shown-apart role, `admin` a role with Administrator, `owner` the
  server's owner; `presence` `active` (online, do not disturb) or `away` (idle, offline), "" where Discord has not
  said; `tz`, `email` and `phone` are never said. Discord gives no one's session a whole server's members (the
  website's side panel is filled range by range): those met are READY's, those of messages, and those a search found.
- `people` with `team` and `query` → `[person]`, 50 at most: those met whose name or username has the query in it. A
  query is first asked of Discord's member search (gateway op 8, as the website's @-box does), waiting two seconds at
  most for its answer.
- `profile` with `team` and `who` → person, with their custom status.
- `presence` with `who` (a list of ids) → `{id: presence}`; `presence` (event) `{"id", "presence"}` when Discord says
  someone's changed.
- `open` with `who` → the direct message with them, as a `chat` (made where there is none; nothing is sent). It is the
  account's, of no server.
- `typing` with `to`: the person is typing. `typing` (event) `{"chat", "from"}`: someone else is, in a chat the helper
  passes on.
- `pins` with `to` → `{"messages": [message]}`; `pin` with `to`, `target` and `remove`.
- `topic` with `to` and `text`: a channel's topic, 1024 characters at most.
- `create_channel` with `team`, `name` and `private` → the new channel's `chat`: a text channel, its name as Discord
  keeps one (`Book Swap` → `book-swap`); a private one is closed to @everyone and open to the person.
- `search` with `team` and `query` → `{"messages": [message]}`: Discord's own search of the server, newest first,
  each message with its `chat`.
- `emoji` with `team` → `[{"name", "url", "alias"}]`: the server's own emoji, by name (`alias` always empty).
- Discord refuses, in its own words, what the person may not do (pin, topic, a new channel without Manage Channels).

### What a message carries

- Discord's markup the app draws as written (bold, italics, strikes, code, quotes, spoilers, `[words](link)`) is
  passed on; mentions of people, channels and roles become `@name`, `#channel`, `@role`; a server's own emoji
  `:name:`; a time written for each reader's clock (`<t:…>`) a date in UTC; a heading a bold line; small print
  (`-#`) plain words; a command's mention `/name`.
- `cards`: a bot's embeds and a link's preview as cards, as Slack's helper gives an app's attachments (`color`,
  `author`, `title`, `link`, `text`, `fields`, `footer`, `ts`); a picture's or a video's preview alone is passed over.
  A poll is a card too: its question, each answer's votes, when it ends. `cards` (event) `{"chat", "target",
  "cards"}` when a message's change brings them (a link's preview arriving, a poll's votes).

Showing a server (`channels`, or `history` of one of its channels) subscribes to its live events as the website does;
each server is also subscribed to as the gateway connects, two seconds apart.

## Ids

All are Discord's own ids (numbers, as strings), passed back unchanged:

- a direct message or a group: its channel id, e.g. `1153138320998400000`.
- a server's channel: `guild:<server id>:<channel id>`. Only these have the `guild:` prefix.
- a message: its id. A person: their user id. `me` is the person's own user id, so it equals the `from` of their
  own messages.
- `handle` is the username (`name`, or `name#1234` for an account not moved to Discord's new usernames).
- `name` is the display name, or the username where there is none; in a server, the person's nickname there.

## Where Discord differs

- `chats`: the newest 20 direct messages and groups (READY's list, sorted by their last message). When the gateway
  connects, the newest 50 are said as `chat` events. Server channels are not listed: `channels` gives them (Servers).
  `snippet` is never given: Discord's list does not carry the last message.
- `chat`: `unread` is how many unread messages Discord counts for a direct message or a group; for a server channel
  1 means "something new" (Discord counts only mentions there). Where Discord has said nothing of a chat's read mark,
  `unread` is 0. A group's `avatar` is its icon, a server channel's the server's.
- `history`: pages of 50 by message id; `before_ts` is not needed and is ignored. `more` is true when the page was
  full. Discord's own notes in a channel (someone added, a call, a pin) are left out.
- `send`: at most 2000 characters. `quote` needs only `id`. Discord's live stream says your own sent message back as
  a `message` event with the same id and `mine` true.
- `send_media`: one file, attached as the website does (Discord gives an upload address, the file is put there, the
  message names it), with `text` as its words.
- `read`: marks the chat read up to `upto`; without it, up to its newest message.
- `react`: a unicode emoji (fully qualified on the way, so ❤ goes as ❤️), or a server's own as `name:id` or
  `<:name:id>`. `remove` takes back the person's own.
- `delete`: your own message (in a server, others' too where the account may manage messages), deleted for everyone.
- `message`: `media[].pointer` is `{"url", "chat", "message", "attachment"}`. Discord signs attachment addresses and
  they run out after about a day; `download` then asks Discord for the message again and fetches the fresh address.
  Mentions are written `@name`, a server's own emoji `:name:`. A forwarded message's words follow its own, quoted
  with `> `. `quote` is `{"id", "text", "from", "name"}` for a reply (`mime` in place of `text` where the message answered is a file with no words; the id alone where Discord sent nothing of it). `reactions` (in `history`) are the person's own only.
- `edited`: said when a message's words change (not when Discord adds a link's preview). `deleted`: a message was
  deleted. `reaction`: anyone's, with a server's own emoji as `:name:`. `receipt`: only from the person themselves
  (they read the chat in Discord's own app), `kind` `read`.
- `unlinked`: Discord refused the token (the gateway closed with 4004, or a request answered 401).
- `who`: someone met in this run, else asked of Discord by id.
- `avatar`: files under `avatars/`, named by a hash of whose picture it is and which; Discord's picture addresses
  need no token.

## Not supported

Nothing in the shared protocol is refused outright. What is partial is listed in README.md under "Not yet"; an op
the helper does not know is answered with an error.
