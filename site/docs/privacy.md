# Privacy and safety

> What is sealed, what the server sees, blocking, reporting, and signing out.

Uplink is built so the people running its server can't read what you say. There are no ads, and the app is open source, so anyone can check.

## What's sealed end to end

| What | Sealed end to end? |
| --- | --- |
| Messages between friends, and in groups of friends | Yes, with [forward secrecy](https://uplinkmessenger.com/docs/privacy/#forward) |
| Circles and spaces: chat, files, polls | Yes, with a key the circle's members share, made anew each week and whenever someone is removed (see [In circles](https://uplinkmessenger.com/docs/privacy/#circles)) |
| Calls | Yes, between the people in them: through Uplink's relay, and straight between devices only with a friend when the relay can't connect you (see [In calls](https://uplinkmessenger.com/docs/privacy/#calls)) |
| Your texts with one person, with [encryption](https://uplinkmessenger.com/docs/encryption/) on | Yes |
| Ordinary texts and picture messages | No: they go through your carrier, as all texts do |
| Telegram, Signal, WhatsApp and Matrix chats | As those networks seal them; they go between your device and the network, not through Uplink |

## What the server sees

- Which installs talk to each other, and when, as any server passing messages would.
- Your device's network address, as any server you connect to does, unless you [hide it from the relay](https://uplinkmessenger.com/docs/privacy/#hide).
- Your username, and your account backup sealed with your password (which it never sees).
- Your verified number, if you verify one, to text you codes. It's shown to nobody unless you choose.
- For a call it carries, the network addresses of the devices in it and how much they send, never what is said or shown.
- What it passes on for you so others see its address and not yours: your [usage](https://uplinkmessenger.com/docs/privacy/#usage) to PostHog, the pages and pictures behind [link previews](https://uplinkmessenger.com/docs/link-previews/), and with the [Wallet](https://uplinkmessenger.com/docs/wallet/), the transfers and addresses the app looks up on a chain's public servers. It keeps no copy and no record of who asked.
- Never: what you write, your files, your recovery words or your password.

## Looking up usernames

Once you've held a username for a week, it's recorded on Monad, a public blockchain (its test network for now), so nobody has to take our server's word for whose it is. The record holds a scrambled form of the name (a hash) and the public key of the account that has it. Anyone can read it, and someone who guesses a name can check the guess against it.

When you look someone up by username, open the profile of someone who has one, or open your own profile in Settings, your device reads that record straight from Monad's public server, not through our relay, so the relay can't change the answer. Monad's server sees your device's network address and the scrambled name, and could work out a name that's easy to guess. It isn't sent who is asking, your messages or your contacts. With **Route through Tor** or the [VPN](https://uplinkmessenger.com/docs/vpn/) on, it sees their address instead of yours; **Route through another relay** doesn't cover this.

## In calls

What the other people in a call can learn about you, and who else is involved:

- **Through the relay first.** Every call starts through Uplink's relay, which passes it along still sealed. The others in the call see your name and picture, not your device's network address (its IP address).
- **Only a friend can ever learn your address.** If the relay can't connect you to a friend, and Direct is on (it is unless you switch it off), the call may go straight between your two devices. Then your friend's device learns your network address, as yours learns theirs. Anyone who isn't your friend, such as someone in a circle's voice space or an open space, always reaches you through the relay alone and never learns it.
- **Finding a direct path.** To find one, your device asks the relay you use (its call server) for its own public address. Nobody else is asked: not Google, not any other public server. This happens only on a call that may go direct, that is with a friend while Direct is on.
- **Never direct, if you prefer.** Switch Direct off under **Settings › Routes** on an Android phone or a computer, or **Calls with friends** under **Settings › Voice and video** on an iPhone or in a browser. Then every call goes through the relay alone, friends' too.

Using what you learn about someone in a call, such as their address, to find, track or attack them is against our [terms](https://uplinkmessenger.com/docs/terms/#no-abuse).

## Hiding your address from the relay

The relay sees your device's network address, as any server you connect to does. **Route through Tor** and **Route through another relay**, switches under **Settings › Security** (and **Hide it from your relay too** on the **Mask my IP address** page), keep it from the relay as well, one way at a time. On a Mac or a PC, the shield in the title bar is green while your address is hidden; press it for **Mask my IP address** and **Route through Tor** as switches, above the [relay map](https://uplinkmessenger.com/docs/relays/#map).

- **Through another relay.** Your connection to your relay goes through a second relay first, which passes it on still sealed. The second relay sees your address and that you reached your relay, but never what you say or who you talk to. Your relay sees only the second relay's address. This is worth it when someone other than whoever runs your relay runs the second one. Only connections to relays go through it. **Two hops**, a switch on the same page, puts a third relay in between, so no single relay sees both your address and your relay.
- **Through Tor.** Everything Uplink connects to goes through the Tor network, using Tor built into the app (Arti, the Tor Project's own Tor written in Rust). Each service gets separate routes through Tor, so no server learns where you are, and it gets past networks that block messengers. A relay with an onion address is reached there, so the connection never leaves Tor. It's slower to connect and uses more battery.
- **Nothing goes around it.** While a way is chosen but not working (Tor still finding its way in, or a relay that doesn't answer), nothing it would carry goes any other way: the app waits, and says so.
- **What it doesn't hide.** The sound and picture of calls still go through your relay's call server, which sees your address for a call it carries, because Tor can't carry live sound well. Direct is off while either way is on, so calls with friends go through the relay too. Telegram, Signal, WhatsApp and Matrix chats, and notifications, go as those networks and your device send them. Updates on a computer are always downloaded straight, never through Tor or another relay.

## On your device

Spam filtering, sorting, translation, summaries, captions and transcripts all happen on your device. Your texts stay in your phone's own store. Plugins say on their pages what they can see.

Plugins from other developers are reviewed before they're listed. They never see your contacts' texts, group texts, encrypted texts or your own (and nothing at all while Uplink can't read your contacts, since it couldn't tell them from strangers), and they have no way to send anything over the internet: a button you press can open the plugin's page in your browser or copy words to your clipboard.

The Marketplace is fetched from our server, which sees your device's address and which plugins you add, and keeps no record of either. A report sends the plugin, what you chose and wrote, and your username only if you say so. A plugin you submit is listed with your username, help address and screenshots.

## Usage

Unless you turn it off, the app tells PostHog, an analytics service, what you do in it, with your username (or, before you have one, an id made for your device): which buttons you press (by the button's own name, such as Send or Mute) and which pages you open and for how long, actions such as sending a message, starting a call or joining a circle, when the app is installed, updated, opened (and how long it took to start) and put away, every few minutes while it is in front or you are in a call that it is still in use, what didn't work (a message that didn't send, a call that couldn't be joined, whether notifications were allowed), the first time you sent a message, made a friend, were in a call or joined a circle, and, where something goes wrong, the kind of error and the place in the app's code (never its words). With each go your device type, its system's version, the app's version, the language the app is in, the country your device's region is set to (such as US) and its time zone's offset, never your address or where you are. This helps us see what's used, what's confusing and what breaks.

- Never: what you write, your files, your contacts, phone numbers, or anyone else's name or username. A button or page named for a person, a circle or anything else of yours is sent as its kind only (a conversation, a circle), never by that name.
- What has not been sent yet waits on your device (the newest few hundred at most), so that nothing is lost while you are offline.
- They go through the relay you use, which passes them on to PostHog with nothing of your device's, so PostHog sees the relay's address, never yours.
- Turn it off in Settings › Share usage. Nothing more is sent from then on, and what was waiting is deleted.

## Blocking and archiving

- **Block** someone from a conversation's menu or their card; an Uplink person when you [report](https://uplinkmessenger.com/docs/privacy/#reporting) them. **Settings › Blocked** lists everyone you've blocked, Telegram and Signal people too, and unblocks them.
- **Archive** a conversation by swiping it left. **Settings › Archived** has them, as does **Archived** at the end of Messages (**Archive** in a dock); a new message brings one back.
- **Mask my IP address** under **Settings › Security** keeps your device's address from everyone you talk to, friends too: every call goes through the relay, and Direct links are made only through link helpers.

## Forward secrecy

Messages between friends, and the copies your devices send each other, are sealed so that they stay safe even if your recovery words, your password or your account backup leak later. Each of your devices makes a fresh key every six hours while you talk, and deletes it about five weeks later, once the relay server can no longer be holding anything sealed to it (it keeps what waits for you for up to 30 days). A message is sealed with a one-off key that is thrown away as soon as it's sent. Someone who saved the scrambled traffic can't open it afterwards, even with your recovery words.

- **What it doesn't cover:** the messages saved on your devices (whoever has your unlocked phone can read your history), who you talk to and when, and data texts. Circles have their own way, a new key each week (see [In circles](https://uplinkmessenger.com/docs/privacy/#circles)).
- **Older versions.** Messages to someone with a device on a version of Uplink from before 22 November 2026 used the earlier sealing alongside. From 20 December 2026 (UTC), such a device gets nothing from an account whose other devices are newer, until it's updated.
- **A device you don't know.** Every half hour, a device of yours that holds your recovery words compares the devices it hears from with your account's list. One using your account that isn't on the list, and has been for six hours, is shown under **Not on your list** on **Settings › Me › Account**'s devices, with a notification on Android. If it's yours (a computer linked to your phone, say), choose **It's mine**. If it isn't, someone may have copied your words or a device.
- If your recovery words leak, someone could pretend to be you from then on. Compare [safety numbers](https://uplinkmessenger.com/docs/friends/) if something seems off, and [start over with new keys](https://uplinkmessenger.com/docs/start-over/) if your words or a device were copied.

## Reporting

Report someone who sends spam, harasses you, pretends to be someone else or shares something illegal. Uplink doesn't scan anyone's messages: a report is how the team hears about it.

- **A message:** press and hold it in a chat with a friend, a group of friends, or a space, and choose **Report**.
- **A person:** open their card (tap their name or picture) and choose **Report**.
- Choose why, add a note if you like, and press **Send report**. Reporting a person also offers to **block** them: you stop being friends, and their friend requests and messages to you are dropped. Unblock them in **Settings › Blocked**.

Our server can't read your chats, so a message report takes the message and up to five messages either side of it with it, because you choose to hand them over. The report is sealed on your device so that only the Uplink reviewer can open it: the server keeps it without being able to read it. Your username goes with it, so the reviewer can tell reports apart; the person you report isn't told who reported them.

**Settings › Reports you've made** lists what you've reported from this device: who, why and when, never the messages.

## In circles

A circle's messages, files and calls being set up are sealed with a key everyone in it has. When the owner or an admin bans or removes someone, the circle gets a new key that only the people still in it receive, so what's said afterwards can't be read by the person removed, even with an old or altered app. What was said before, they may have kept. See [Removing someone](https://uplinkmessenger.com/docs/roles/#remove).

- **A new key each week.** The device of an owner or admin, online with the circle open, makes a new key once the newest is a week old and something has been said under it: every 7 days up to 1,000 member devices, 14 days up to 10,000, 30 days past that. Someone who copied a member's device reads the circle for about two weeks at most.
- **Right now.** The owner and admins have **Renew this circle's key** under **Circle settings › Overview › Encryption**. Old messages stay readable.
- **Post-quantum.** The key is handed to each member device sealed [post-quantum](https://uplinkmessenger.com/docs/post-quantum/) from 0.13.25.
- **Not forward secret.** Members keep the keys they held, so a member's stolen device opens what was said while it was in. A new key keeps a copy out of what comes after, not out of what came before.
- A device on a version of Uplink from before 26 November 2026 can't read a circle after its first new key until it's updated.

## Leaving

- **Settings › Me › Remove everything about me** unlinks every account and your number, and clears your watch list, on the phone and on the server.
- **Settings › Me › Account › Sign out of this device** signs the device out. On an iPhone or a computer without a phone it offers to delete everything of your account from it too, and a browser always does; an Android phone, or a computer linked to one, keeps its texts and conversations. Remove other devices from **Signed in on these devices**.

---

This page on the web: https://uplinkmessenger.com/docs/privacy/
