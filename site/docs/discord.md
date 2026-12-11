# Discord

> Your Discord direct messages, and your servers as workspaces on the rail, through the Discord plugin.

The Discord plugin brings your Discord into Uplink: your direct messages and group chats among your conversations, and each server you're in as a **workspace** on the rail, which opens the way a circle does, with its channels, its people and its threads. There is no Discord voice in Uplink: voice channels aren't shown, and calls stay in Discord.

> **Discord doesn't allow this.** Discord has no way in for other apps. The plugin signs in with your browser's own Discord session, as discord.com does. Discord's terms forbid automating a user account, and Discord can disable an account it finds doing so. Uplink tells you this before you connect. Only link an account you could live without.

## Connect Discord

1. **Switch the plugin on**

   Open **Settings › Connections › Plugins › Discord**, read the warning, and turn on **Use Discord**.
2. **Sign in with your browser**

   The easy way is the [browser extension](https://uplinkmessenger.com/docs/browser-extension/): sign in to Discord in Chrome and open one of its pages once, and every device of yours is signed in. Or paste a request copied from discord.com's developer tools: any request to `discord.com/api`, the one with an authorization header.
3. **Choose your servers**

   Once you're signed in, the plugin's page and Discord's page in **Settings › Connections** list your servers under **Servers**, each with a switch. One switched off is left out: not on the rail, and nothing from it is loaded, counted or notified. Servers you join later are on.

## Servers on the rail

Each server you keep is a face on the rail, below your circles. Press it and it opens as a circle does: its channels under their categories, in Discord's own order, with a thread or a forum's post listed under its channel.

- Read and write in its channels, with replies, reactions, pictures and files. A channel you may only read says so, and a channel's slow mode is kept.
- **People** lists who is in the server, with their profiles and whether they're on; you see who's typing.
- **Search** finds messages across the server; **Pinned messages** shows a channel's pins; the server's own emoji are there to use. Where your role in the server lets you, you can make a channel or change its topic.
- Mutes follow Discord: a server, category or channel muted in Discord counts nothing in Uplink and makes no notification.
- Your direct messages and group chats belong to your Discord account, not to a server, so they stay among your conversations in Messages.

## Where it works

The plugin runs on a Mac and on Android phones. iPhones and browsers don't let an app start the helper Discord needs. One sign-in covers every server your account is in.

> **Not yet tried on a real account.** Discord servers on the rail arrived in 0.13.53, and following Discord's mutes and choosing servers in 0.13.54. They were built against a stand-in for Discord and have not yet been run against a real Discord account, so the first real sign-in is their test. Please send what goes wrong with **Share feedback**.

---

This page on the web: https://uplinkmessenger.com/docs/discord/
