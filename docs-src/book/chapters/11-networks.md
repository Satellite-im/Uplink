# 9. All your chats in one inbox

Most people don't talk on one app. There's a family group on WhatsApp, work on Slack or Teams, old friends on Telegram, a few privacy-minded people on Signal, a gaming crowd on Discord, and texts underneath it all. Every one of those is a separate app with its own notifications and its own unread counts.

Uplink can bring them into one list. Link your other chat accounts and their conversations appear in Messages beside your texts, friends and circles. You read, reply, react and search them in one place, with one set of notifications. Your messages travel between your device and each network directly, never through Uplink's servers, and each network still holds its own conversations, so nothing is moved or lost by linking.

This chapter covers which networks can be linked, how each signs in, what's honest to know about the ones that don't officially allow other apps, and two tools that make a busy inbox bearable: the browser extension that signs your devices in, and Human check, which holds strangers at the door.

## Official networks and plugins

Networks come in two kinds.

**Official networks** are part of Uplink from the start: **Telegram** and **Signal**. They're under **Settings › Connections**, ready to sign in to. Your texts are separate from both, and on by default on Android.

**Network plugins** are the rest: **WhatsApp**, **Matrix**, **Microsoft Teams**, **Google Chat**, **Messenger**, **Instagram**, **Discord**, **X** and **Slack**. They're off until you switch them on, and while off they don't run, don't connect, and show no chats. Open one under **Settings › Connections › Plugins** and turn on **Use network** to connect it. Turn it off and it's signed out and left alone.

<figure>
<m-screen title="Connections" back>
  <m-section title="Connected"><m-row icon="send" hue="cyan" label="Telegram" hint="Signed in as @you" chev/></m-section>
  <m-section title="Official networks"><m-row icon="message-square" hue="blue" label="Signal" hint="Not signed in" chev/></m-section>
  <m-section title="Plugins"><m-row icon="message-circle" hue="green" label="WhatsApp" hint="Off" chev tap/><m-row icon="hash" hue="slate" label="Matrix" hint="Off" chev/></m-section>
</m-screen>
<figcaption>Settings › Connections: the official networks, and the plugins that stay off until you turn them on.</figcaption>
</figure>

The difference matters because many of these networks don't officially let other apps in. A plugin signs in the way the network's own website or app does. Some networks tolerate that; some forbid it in their terms and may limit or ban an account they catch doing it. So each plugin shows a plain warning before it connects, and you agree to it first. The rule of thumb is simple: only link an account you could live without.

| Network | How it signs in | What it brings |
|---|---|---|
| Telegram | Your number and a code | All your chats, with history |
| Signal | Linked as a device, by QR code | Everything from when you link |
| WhatsApp | Linked as a device, by QR code or an 8-character code | Your chats |
| Matrix | Any server, in your browser, or with a password | Rooms and direct messages, encrypted ones too |
| Microsoft Teams | Work or school account | Your Teams chats |
| Google Chat | Google Workspace account | Your Google Chat messages |
| Messenger, Instagram | Your browser's sign-in | Direct messages |
| Discord | Your browser's sign-in | Direct messages and group chats |
| X | Your browser's sign-in, and your X Chat passcode | Direct messages |
| Slack | Your browser's sign-in | One workspace's channels and direct messages |

**Coming soon:** **Bluesky** and **Mastodon** direct messages are built but not yet offered; they show as Coming soon in Settings. LinkedIn was tried and removed, because LinkedIn signed the session out whenever another app used it.

## Signing in, network by network

### Telegram

1. Open **Settings › Connections › Telegram › Sign in to Telegram**.
2. Type the number of your Telegram account, with its country code, and tap **Next**.
3. Telegram sends a code to your Telegram app, or texts it. Type it in.
4. If your account has a cloud password, Uplink asks for it.

<figure>
<m-screen title="Sign in to Telegram" back><m-field label="Your phone number" value="+1 555 010 0199"/><m-btn kind="primary" tap>Next</m-btn></m-screen>
<figcaption>Signing in to Telegram with your number; a code follows in Telegram itself.</figcaption>
</figure>

Your chats arrive with their history. On a computer you can choose **Sign in with your phone** instead and approve it in Telegram on your phone, with no code to type.

Telegram is the most complete network in Uplink, because Telegram publishes an official library for other apps to use. Uplink uses that library, so what you do in Uplink is exactly what Telegram's own apps would do.

### Signal

Signal has no way in for other apps, but it lets you link extra devices, the way Signal Desktop is linked. Uplink becomes one of those devices.

1. Open **Settings › Connections › Signal › Link Signal**. A QR code appears.
2. On the phone where Signal is set up, open Signal's **Settings › Linked devices › Link new device**, and scan the code.

Signal doesn't give a new linked device any history, so messages from before you linked don't come over; everything from then on does. Signal on a Mac works today; **Signal on Windows** is coming soon.

### WhatsApp

WhatsApp has no official way for other apps to link, and it may ban accounts it sees using unofficial ones. Uplink tells you so before linking, and means it.

1. Open **Settings › Connections › WhatsApp** and turn on **Use WhatsApp**. The warning appears; tap **I understand, link WhatsApp** to go on.
2. Scan the QR code with WhatsApp's **Linked devices › Link a device**, or choose **Link with phone number instead** and type the 8-character code into WhatsApp on your phone.

<figure>
<m-screen title="Link WhatsApp to Uplink" back><m-p>Scan this with WhatsApp</m-p><m-qr/><m-btn kind="ghost" tap>Link with phone number instead</m-btn></m-screen>
<figcaption>Linking WhatsApp as another device, by its code or by an 8-character code typed on the phone.</figcaption>
</figure>

**WhatsApp on Windows** is coming soon; it works on Android and Mac.

### Matrix

Matrix is an open network of many servers, and any of them works. Open **Settings › Connections › Matrix**, type your server or your whole user id, such as `@you:matrix.org` (empty means matrix.org), and sign in in your browser. Servers that still accept a password have **Or with a password**. Matrix rooms can be end-to-end encrypted; to read older encrypted messages, use **Unlock older messages** with your Matrix recovery key.

### Microsoft Teams and Google Chat

Both are plugins, switched on under **Settings › Connections › Plugins** like the others. **Microsoft Teams** is for work or school accounts, and your organisation's IT may need to approve Uplink before it can connect. **Google Chat** is for Google Workspace accounts, not personal Gmail.

### Messenger, Instagram, Discord, X and Slack

These five have no way in for other apps at all, so Uplink signs in with your browser's own session: the same cookies a browser uses to keep you signed in on their websites. There are two ways to give Uplink that session:

- **The browser extension**, which does it for every device of yours at once. This is the easy way, and the next section explains it.
- **Paste a request** copied from the site's developer tools, for people who'd rather not install an extension.

What each brings:

- **Messenger** and **Instagram**: your direct messages.
- **Discord**: your direct messages and group chats. This is separate from linking a Discord server's voice channels, which uses Uplink's bot and is covered later in this chapter.
- **X**: your direct messages. They're end-to-end encrypted on X, so Uplink asks once for your 4-digit X Chat passcode, the one x.com/messages asks for, and doesn't keep it.
- **Slack**: one workspace's channels and direct messages.

None of them allows other apps. Discord's terms forbid automating a user account and Discord can disable an account that does it. X may lock or limit an account. A Slack workspace's admins can sign the session out. Uplink can't change any of that; it can only be honest about it.

## The browser extension

Signing in with a browser session is fiddly: you'd have to copy a request out of developer tools, and do it again on every device, and again whenever the site refreshes your sign-in. The **Uplink keys** extension does all of that for you. You sign in to those networks in Chrome as you always do, and every device signed in to your Uplink account is signed in too.

### Adding it

It isn't in the Chrome Web Store yet, so Chrome adds it from a folder you download. Edge, Brave and other browsers built on Chrome take it the same way.

1. Download `uplink-keys.zip` from the docs and unzip it. Keep the folder somewhere permanent, not a Downloads folder you clear: Chrome loads the extension from it each time it starts.
2. Go to `chrome://extensions` and turn on **Developer mode**, at the top right.
3. Click **Load unpacked** and choose the folder. **Uplink keys** appears in the list. Pin it from the puzzle piece in the toolbar.
4. Click it and sign in with your Uplink username and password. If your account has a verified phone number, choose **Text me a code** and type the code. That is what lets it seal your sign-ins so only your devices can open them.

### Using it

Sign in to Messenger, Instagram, Discord, X or Slack in that browser. Discord and Slack need one of their pages opened once after you sign in, so the extension sees the sign-in they send with each request. A few seconds later the extension seals that sign-in and hands it to Uplink's relay. Each of your devices picks it up, switches on that plugin and signs in. When the sites refresh your sign-in, it's sent again by itself.

It also sets up **Google Messages** for a computer. Normally that means opening a private window, signing in to Google and copying a request out of developer tools. With the extension:

1. In `chrome://extensions`, open **Details** on Uplink keys and turn on **Allow in Incognito**. It only ever opens its own private window, for this.
2. In the extension, choose **Set up Google Messages**. A private window opens on Google's sign-in. Sign in with the Google account your Google Messages uses. The window closes by itself once Uplink has the sign-in.
3. On the device you want it on, open **Settings › Google Messages** and choose **Use the Google sign-in from your browser**. Google Messages on your phone asks you to tap an emoji: tap the one Uplink shows. That last tap is Google's own check and can't be skipped.

### What it can and can't see

The extension is deliberately narrow:

- It reads only the sign-in cookies of Messenger, Instagram, Discord, X and Slack; the sign-in Discord and Slack send with their own requests; and Google's cookies from the private window it opens for Google Messages. Nothing from other sites, and nothing from the pages themselves.
- It never reads your browser's own Google sign-in, only the private window's.
- What it sends is sealed with a key made from your account's recovery words. Uplink's relay keeps one sealed copy for your account and can't open it.
- Discord and Slack tokens are kept in memory only while you're signed in; cookies are kept as a fingerprint, not themselves; both are dropped when you sign out.
- Your password is used the moment you type it and never kept. Unless you tick **Stay signed in**, the extension forgets your account when the browser closes.

To stop, sign out of the extension or remove it from Chrome. Your devices keep the sign-ins they already have until you sign out of those plugins in Uplink.

## On every device

Sign in to a network once and your other devices follow, whether the sign-in came from the extension or from one device. A device that was off, or whose first try failed, tries again after 5 minutes, 30 minutes, 3 hours and 20 hours. A network you switched off on purpose stays off on that device, and one you signed out of isn't signed back in behind your back. Switching a network plugin on or off on one device syncs to the others.

## Living with networks in Messages

Once linked, a network's conversations behave like any other row in Messages. They sort with everything else, show unread counts, can be pinned, muted, archived and snoozed, and search finds them. A small logo by each row's picture says which network it came from.

### Formatting, reactions and edits

Uplink's formatting marks (Chapter 7) are drawn in network chats too, and sent as each network understands them where it can. Reactions appear as pills under messages in group chats and channels. Edits and deletions work where the network allows them.

### Threads

A thread in Slack, Google Chat or Matrix stays a thread in Uplink. Its replies are kept off the main chat, under an "N replies" card on the message they answer. Press it to read the thread: beside the chat on a computer, as its own page on a phone. **Reply in thread** sends into the network's own thread, so people there see your reply where they expect it.

A reply in a Slack thread doesn't move its channel to the top of Messages. Busy Slack workspaces have threads going all day, and before 0.13.40 a channel would jump to the top every time someone replied deep in an old thread.

### Pictures and files

Pictures and files from Discord, Slack, X, Messenger, Instagram, WhatsApp and Matrix are fetched once and kept, so they don't download again every time a chat is drawn.

### Unlinking

Open the network in **Settings › Connections** and sign out or unlink. Its chats leave Uplink. Nothing is deleted from the network itself.

## Human check: strangers wait at the door

Linking many networks has a cost: more ways for spam bots to reach you. A Telegram account can be messaged by anyone who has your username, and plenty of those messages come from bots. **Human check** is a plugin that holds a first message from someone new until its sender proves they're a person.

It's off until you add it, from **Settings › Plugins**. On its page you choose which networks it guards; each is off until chosen. For a guarded network, a new chat is one that:

- wasn't there when you turned the guard on;
- is one to one, unless you choose to guard groups too;
- isn't from the network's own account or a known bot;
- is from someone not in that network's contacts;
- you never wrote in yourself.

Such a chat is held at once. It appears in no list, in no unread count, and makes no notification. Uplink then sends one short question in that chat, saying plainly that it's an automatic check from your app. The question is easy for a person and hard for a bot that sends the same message to thousands: arithmetic written in words ("What is seven plus five?"), a word picked out of a sentence ("What is the third word of: …?"), or a small riddle.

The sender's next messages are judged on your device:

- A right answer lets the chat through. From then on it's a chat like any other.
- A wrong answer gets one more question.
- A second wrong answer leaves it held, and nothing more is sent.

A short answer with the right word in it passes: "12", "it's 12" and "twelve!" all count. A long reply that throws every number at the question doesn't.

<figure>
<m-screen title="Unknown sender" back>
  <m-bubble from="them" time="22:14">hey whats up, are you free tonight?</m-bubble>
  <m-bubble from="me" time="22:14">This is an automatic check from my app. What is seven plus five?</m-bubble>
  <m-bubble from="them" time="22:16">12</m-bubble>
</m-screen>
<figcaption>Human check at work: one question in the chat, answered by a person, and the chat is let through.</figcaption>
</figure>

Held chats aren't lost. A **Held** row over Messages opens a page of everything waiting, where you can let a chat in or block it by hand. Writing in a held chat yourself lets it in too.

The questions are made and checked on your device; nothing about a chat leaves it except the question itself, sent in that chat. Two devices signed in to the same account ask the same question in the same chat, so a sender is never asked twice. Human check works on phones and computers alike.

## Discord servers' voice channels

Discord doesn't let you link your account to other apps, but a Discord server can be linked to Uplink through Uplink's bot, and then its voice channels show in Uplink. Press one and you're talking in that Discord channel from Uplink: the bot joins it and carries sound and chat both ways.

### Linking a server

Someone who can manage the Discord server does the first step. After that, anyone with the code can link it.

1. In Uplink, tap **New** at the foot of the rail, then **Add a Discord server**.
2. Tap **Add the bot to your server**. Discord opens: pick the server and authorise the bot. Skip this if the bot is already there.
3. In any channel of the server, type `/ghost link`. The bot answers with a six-character code that only you see. It works once, for 10 minutes.
4. Back in Uplink, type the code and tap **Link the server**.

### Talking there

The server shows in Messages as a group, its voice and stage channels as spaces, with who's in each. Press one to join. Uplink's bot joins that channel on your behalf, and you talk to the people there:

- People in Discord see the bot speak as **Uplink · your name**.
- Messages you write in the space go to the channel's chat in Discord, and theirs come back.
- People from Discord are marked as such in the call. Their volume and mute work like anyone's.

<figure>
<m-screen title="Messages">
  <m-section title="My Discord server">
    <m-space kind="voice" name="General voice" line="Riley, Sam in Discord" tap/>
    <m-space kind="voice" name="Gaming" line="Nobody yet"/>
  </m-section>
</m-screen>
<figcaption>A linked Discord server's voice channels, shown as spaces with who's in each.</figcaption>
</figure>

### The bot's commands

| In Discord | Does |
|---|---|
| `/ghost link` | Gives a one-time code to link the server in Uplink |
| `/ghost status` | Says how many Uplink links the server has |
| `/ghost unlink` | Takes every link away; the server's group in Uplink says so |

The bot sees what any member of a voice channel sees: who's in it, and the sound and chat of the channel it's bridging while someone from Uplink is in it. The link itself is a token kept on your device only.

## In short

- Telegram and Signal are built in; WhatsApp, Matrix, Teams, Google Chat, Messenger, Instagram, Discord, X and Slack are plugins, off until you switch them on.
- Networks without a way in for other apps may limit accounts that use one. Link only what you can afford to lose.
- The Uplink keys extension signs every device in from your browser, and seals what it sends.
- Threads from Slack, Google Chat and Matrix stay threads.
- Human check holds strangers' first messages until they answer a simple question.
- Discord servers' voice channels can be joined from Uplink through its bot.
