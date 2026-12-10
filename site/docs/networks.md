# Telegram, Signal and more

> Your other chats in one inbox: linking Telegram, Signal, WhatsApp and Matrix.

Link your other chat accounts and their conversations show in Messages beside your texts: read, reply, react, all in one place. Each is in **Settings › Connections**, one section per network. Your messages go between your device and that network directly, never through Uplink's server.

## Official networks and plugins

**Telegram** and **Signal** are Uplink's official networks: they're there from the start, under **Settings › Connections**, ready to sign in to. (Your texts, through Google Messages, are separate and on by default.)

The others — WhatsApp, Matrix, Microsoft Teams, Google Chat, Messenger, Instagram, Discord, X and Slack — are **plugins**. They're off until you switch them on, and while off they don't run or show any chats. Open one under **Connections › Plugins** and turn on **Use *network*** to connect it; turn it off and it's signed out and left alone. Plugins aren't official Uplink connections: each signs in the way that network's own website or app does, and some don't allow other apps at all, so you agree to a warning first. If you'd already connected one, it stays on when you update.

## Telegram

1. **Your phone number**

   Open **Settings › Connections › Telegram › Sign in to Telegram** and type the number of your Telegram account, with its country code.
2. **The code**

   Telegram sends a code to your Telegram app (or texts it). Type it in.
3. **Your two-step password, if you have one**

   If your Telegram account has a cloud password, Uplink asks for it. Then your chats arrive.

On a computer, you can tap **Sign in with your phone** instead and approve it on your phone.

## Signal

1. **Link Signal**

   Open **Settings › Connections › Signal › Link Signal**. A QR code shows.
2. **Scan it with Signal**

   On the phone where Signal is set up: Signal's **Settings › Linked devices › Link new device**, then scan the code. Uplink becomes one of your linked devices, like Signal's desktop app.

Messages from before you linked don't come over; everything from then on does.

## WhatsApp

> **WhatsApp doesn't support this.** WhatsApp has no official way for other apps to link, and it may ban accounts it sees using unofficial apps. Uplink tells you this before linking. Only link an account you could live without.

1. **Read the warning**

   WhatsApp is a plugin: open **Settings › Connections › WhatsApp** and turn on **Use WhatsApp** first. It shows the warning; tap **I understand, link WhatsApp** to go on.
2. **Scan or type the code**

   Scan the QR code with WhatsApp's **Linked devices › Link a device**, or tap **Link with phone number instead** and type the 8-character code into WhatsApp.

## Matrix

Any Matrix server works. Open **Settings › Connections › Matrix**, type your server or whole user id (like `@you:matrix.org`; empty means matrix.org), and sign in in the browser. Servers that still take a password have **Or with a password**. To read older encrypted messages, use **Unlock older messages** with your recovery key.

## Microsoft Teams and Google Chat

Both are plugins, switched on like the others under **Settings › Connections › Plugins**. **Microsoft Teams** is for work or school accounts, and your IT may need to approve it. **Google Chat** is for Google Workspace accounts.

## Coming soon

| Network | Status |
| --- | --- |
| Bluesky | (Coming soon) Built; sign-in uses an app password with direct messages allowed. |
| Mastodon | (Coming soon) Built. |

Discord isn't linked as an account (Discord bans that), but its voice channels can be: see [Discord servers](https://uplinkmessenger.com/docs/discord/).

## Threads

A thread in Slack, Google Chat or Matrix stays a thread in Uplink: its replies are kept off the main chat, under an **N replies** line on the message they answer. Press it to read the thread (beside the chat on a computer, as its own page on a phone). **Reply in thread** sends into the network's own thread, so people there see it where they expect it. A reply in a Slack thread doesn't move its channel to the top of Messages.

## On every device

Sign in once and your other devices follow: the [browser extension](https://uplinkmessenger.com/docs/browser-extension/) or one device's sign-in reaches the rest. A device that was off, or whose first try failed, tries again after 5 minutes, 30 minutes, 3 hours and 20 hours. A network you switched off on purpose stays off, and one you signed out of isn't signed in again behind your back.

## Messages from strangers

The [Human check](https://uplinkmessenger.com/docs/human-check/) plugin can hold a first message from someone new on the networks you choose until they answer a question, out of Messages and without a notification.

## Unlinking

Open the network in **Settings › Connections** and sign out or unlink. Its chats leave Uplink; nothing is deleted from the network itself.

## Discord, X and Slack

These three sign in with your browser's session, as Messenger and Instagram do: the [browser extension](https://uplinkmessenger.com/docs/browser-extension/) does it for every device, or paste a request copied from the site's developer tools. **Discord** brings your direct messages and group chats (this is apart from linking a server's voice channels, which uses Uplink's bot). **X** brings your direct messages; they're end-to-end encrypted, so Uplink asks once for your 4-digit X Chat passcode (the one x.com/messages asks for) and doesn't keep it. **Slack** brings one workspace's channels and direct messages.

None of them allows other apps. Discord's terms forbid automating a user account and Discord can disable an account that does; X may lock or limit an account; a Slack workspace's admins may sign the session out.

---

This page on the web: https://uplinkmessenger.com/docs/networks/
