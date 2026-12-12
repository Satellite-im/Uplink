/// What each release brought, as people read it (Matt, 2026-11-19: "Implement a changelog that pops up ever time a new
/// update is released with release notes").
///
/// The newest first. Each release adds its entry here before it goes out: tool/release.mjs, release-mac.mjs and
/// release-windows.mjs refuse a version with no entry (tool/lib/notes.mjs). Write for the people using the app: what
/// they can now do or what now works, a line each, in plain words, no file names. The first time the app opens after
/// updating, the entries it has not shown yet come up in What's new (lib/ui/whats_new.dart); Settings › About shows
/// them again.
library;

import 'package:flutter/foundation.dart';

/// One release's entry: its version, its day, and a line for each thing it brought.
@immutable
class ReleaseNotes {
  const ReleaseNotes(this.version, this.date, this.notes);

  /// "0.9.22", as pubspec.yaml's version has it before the "+".
  final String version;

  /// When it went out, "2026-11-19".
  final String date;
  final List<String> notes;
}

/// Every release's entry, the newest first.
const List<ReleaseNotes> changelog = [
  ReleaseNotes('0.13.65', '2026-12-12', [
    'A circle\'s space on your website: open a texting space to websites in its settings, and people can read and write there from your page. The rest of the circle stays private. It is off until you turn it on.',
  ]),
  ReleaseNotes('0.13.64', '2026-12-12', [
    'Removed means removed: a device taken off your account loses its keys, its copy of your wallet\'s key and My files at once. For one that was lost or stolen, Uplink also tells you to start over with new keys.',
    'Starting over, even if interrupted: if the connection drops or Uplink closes while you change to new keys, it carries on by itself and shows how far it has got.',
    'Videos that are what they say: a file is checked to be a real video or sound before it plays, and one on your device can\'t make Uplink contact an address.',
    'Stricter with received files: more kinds of file that run something are shown in their folder and not opened, and a file whose name hides what it is gets looked at first.',
    'Signed out, and cleared: signing out of a network also clears the names, numbers and pictures it left in Uplink, and holds if you were offline when you did it.',
    'Signed by who wrote it: messages, edits and deletions in a circle\'s spaces carry their writer\'s signature.',
    'Encryption, reviewed again: what a second AI review of Uplink\'s encryption found is fixed.',
    'Calmer and lighter: the nameplate at the foot of the sidebar stays still until you point at it, and busy circle chats ask less of your device.',
    'Plugins from a file on Linux: you can pick a plugin file there, and load it again after changing it.',
    'Claude\'s browser starts again: if the browser is slow to start during a task, Claude tries again and carries on.',
  ]),
  ReleaseNotes('0.13.63', '2026-12-12', [
    'Safer files from other networks: a program someone sends you there is shown in its folder, never opened from the chat, and files Uplink saves from those networks are marked as from the internet.',
    'Your username, signed only by you: Uplink puts a username on Monad, or gives one up there, only when it is your own.',
  ]),
  ReleaseNotes('0.13.62', '2026-12-11', [
    'A computer on its own: a computer keeps its own account, friends and chats. Linking a phone is now an extra that adds its texts, under Settings › Your phone.',
    'Go anywhere with one press: Cmd+K or Ctrl+K finds any chat, circle or setting and runs what Uplink can do.',
    'You, at the foot of the list: your face, your nameplate and Settings in one place, which opens up for a call or a new message.',
    'An automod for circles and spaces: slurs, hate, death threats and urging self-harm are blocked, abuse is held for a moderator, and the owner sets each kind.',
    'Networks when you want them: on a computer, the part that connects a network is downloaded when you first switch it on, so Uplink itself is smaller. Telegram and Signal are plugins like the rest.',
    'More networks on Linux: Google Messages, Messenger, Instagram, Discord, X and Slack.',
    'A security review, and its fixes: Uplink\'s encryption, sign-ins, relays and direct connections were gone through with AI reviews, and most of what they found is fixed here. The site\'s Audit page has the list.',
    'Signing out means signed out: signing out of a network also takes its sign-in off the relay and deletes the files it brought to your device.',
    'My files beside a linked phone: My files is in the sidebar on a computer that is linked to a phone.',
    'Lighter while it runs: checking the relays no longer leaves connections open, and calls and saved history ask less of your device.',
  ]),
  ReleaseNotes('0.13.61', '2026-12-11', [
    'Friend requests that land: a declined request reaches the person who asked and stops coming back, and two people who add each other at the same moment become friends.',
    'Phone and computer on two relays: what you write from either reaches your friends, whichever of them signed in last.',
    'A username given up stays given up: moving between Uplink\'s relays no longer claims it back, and name@satellite.im finds the person from every relay.',
    'Keys for newcomers: someone who joins a circle by invite after its key changed gets the key at once, and a circle link opened while nobody is online still brings the circle.',
    'Circle rules kept: a post in a space someone may not write to is shown to nobody, someone let back after a ban stays in, and a circle\'s maker is told when people join.',
    'History in someone\'s own words: catching up from another member shows only what that member wrote, so nobody can put words in anyone else\'s mouth.',
    'Files in the browser: Files spaces work again in the web app at satellite.im/app.',
    'Tor to the onion: the first connection to the relay\'s onion through Tor is given the time it needs, not cut off after ten seconds.',
  ]),
  ReleaseNotes('0.13.60', '2026-12-11', [
    'Verified on Monad: a username backed on Monad shows Monad\'s logo with a link to the block explorer, and its profile carries a "Verified on Monad" pill that opens the transaction.',
    'Leaders post, everyone comments: a circle\'s role can be given the comment permission, so a space\'s leaders post and everyone else talks under each post.',
    'Cards in messages: apps built on Uplink with the SDK can put cards, such as a trade with its buttons, in a space\'s messages, and Uplink draws them.',
    'Discord without the voice bot: Discord servers stay workspaces on the rail, and the old voice bridge bot is gone.',
    'Clearer usage reports: with Share usage on, the app also says what didn\'t work (a message that didn\'t send, a call that couldn\'t be joined), whether notifications were allowed, how long it took to start, that it is still in use every few minutes, and the country your device is set to, never your address. Settings › Privacy › Share usage turns it off.',
  ]),
  ReleaseNotes('0.13.59', '2026-12-10', [
    'Model and effort for Claude: choose the model (Fable, Opus, Sonnet or Haiku) and how hard Claude thinks from the buttons over the Claude chat\'s box, for a new task or a reply in its thread; Settings › Claude has a default effort.',
    'Stop in the thread: while Claude works on a task, Stop sits where Send is in the task\'s thread, and the Claude chat no longer offers emoji, stickers or voice messages.',
    'Tasks sorted for Claude: All, Needs you, Working, Done and Archived over the Claude chat, and Archive on a finished task puts it away on all your devices.',
    'Questions only when asked: a Claude task says it is waiting for your answer only when Claude really asks you something, not after every summary.',
    'Claude reconnects: a task whose connection to Anthropic drops tries again for a few minutes, and what didn\'t reach your phone is sent once you are back.',
    'Members lists that stay right: someone kicked from a circle, or from another circle of a blend that has ended, leaves its members list.',
    'A resizable thread: on a computer, a thread beside its chat can be dragged wider or narrower, and its header lines up with the chat\'s.',
    'Username on Monad, unstuck: a phone no longer stays on "Putting your username on Monad…" once the name is on the chain.',
  ]),
  ReleaseNotes('0.13.58', '2026-12-10', [
    'Usernames on Monad: a username held for a week is written on Monad, signed with your own key, so anyone can check who holds it without trusting Uplink\'s relay; Settings › Profile shows where yours stands, and adding a friend warns if the relay and Monad disagree.',
    'A wallet on Monad alone: a connected wallet sends MON and USDC on Monad, and Ethereum, Base and Solana are gone, so there is one network to get right.',
    'A cleaner wallet page: no top bar with a back arrow and refresh; leave it from the rail like any other place.',
    'Open source under MIT: Uplink and its parts are now under the MIT licence, the most open there is; only the network helpers built on mautrix stay AGPL.',
  ]),
  ReleaseNotes('0.13.57', '2026-12-10', [
    'Wallet page: a wallet on the rail under Contacts opens your wallet full screen, with Overview, Balances, Deposit, Withdraw, Stardust and Activity down the side, clear amounts and a mark for every coin and network.',
    'Withdraw to any address: on the wallet page, send coins or Stardust to any address, an exchange\'s too; Uplink checks the address is on the right network and shows the fee before you approve.',
    'Held chats in the filter: the "held for a human check" banner over Messages is gone; the held chats are a line at the end of the filter menu, with how many.',
    'Top threads only: a circle\'s list shows the three threads of a space most lately replied to; the rest are in the space\'s chat.',
    'A bigger window: Uplink opens a third larger on the Mac and Windows.',
    'Recovery words first: just after you sign up, the Stardust guide and What\'s new wait until you have closed your recovery words, and the title bar stays bare over them.',
  ]),
  ReleaseNotes('0.13.56', '2026-12-10', [
    'Pictures for Claude: send pictures, PDFs and other files to the Claude chat, with a task or in its thread, and Claude sees them; Claude can send files and screenshots back to you in the thread.',
    'Claude browses the web: on a computer with Chrome, Claude can open web pages in a hidden browser, read them, click and type in them and take screenshots, with Anthropic\'s own browser tool.',
    'My files on the rail: My files is now a folder on the navigation rail under Contacts, and the + is at the very bottom of the rail.',
    'Quieter sign-up on a computer: while you sign up or sign in, the title bar shows only the title, without Stardust, Share feedback or the other buttons.',
    'Stardust in icons: the Stardust window says more with icons and less text, with small Feedback, Invite, Send and Shop buttons, and no badge picker.',
  ]),
  ReleaseNotes('0.13.55', '2026-12-10', [
    'Message buttons in view: the bar of quick reactions, Reply and Edit over a message now stays inside the chat, never over the chat\'s name and picture or a phone\'s status bar.',
    'Home scrolls with the rail: the Uplink button at the top of the rail now scrolls with your circles and workspaces.',
    'Profile panel: what scrolls under it fades away behind it, it no longer lights up under the pointer, and its Settings button is round.',
    'Settings list like your chats: the sections beside Settings are chosen and hovered as a soft card, as your conversations are, with no lines between them.',
    'Android status bar: the strip under the status bar is the sidebar\'s dark grey, not black, with a fine line under it.',
    'Claude on the right computer: a computer with no Anthropic key leaves a Claude task to one of your computers that has a key, instead of failing it with "no API key".',
  ]),
  ReleaseNotes('0.13.54', '2026-12-10', [
    'Profile panel: your picture, your name on its nameplate, and Settings now sit in a panel at the bottom of the sidebar, as in Discord, and New and Contacts scroll with your circles in the rail.',
    'Rail folders: drag circles, Slack workspaces and Discord servers into any order on the rail (hold and drag on a phone, click and drag on a computer), and drop one onto another to make a folder you can name, colour, open and close.',
    'Choose your Discord servers: switch each server on or off on the Discord plugin\'s settings page; one switched off leaves the rail and stays quiet.',
    'Discord mutes: a server or channel muted in Discord is quiet in Uplink too, with no unread count and no notifications, and a mute for a while ends on time.',
    'Typing quill: a small feather quill writes beside "is typing…" and the Claude chat\'s working line, in place of the three dots.',
    'Summarizing on TL;DR: an animated card at the top shows only while your chats are actually being summed up, and a summary reads no more than a chat\'s newest 20 messages.',
    'Pin Claude: the Claude chat can now be pinned and unpinned like any other chat, and stays the way you left it.',
    'Friend requests: new requests now show a number on the Contacts button and on the Mac dock icon, and it clears once you answer.',
    'Stardust everywhere the same: your Stardust is always counted by Uplink\'s own relay, whichever relay you\'re connected through, and the Uplink wallet\'s page no longer shows Stardust while another wallet is linked.',
    'Fixes: in a chat that joins one person\'s chats, choosing Uplink takes effect at once; on Android the strip under the status bar is one solid colour across the whole app.',
  ]),
  ReleaseNotes('0.13.53', '2026-12-10', [
    'Discord servers on the rail: each Discord server you\'re in is on the rail as a Slack workspace is, with its text and announcement channels under their categories, threads under their channels and a forum\'s posts. People, profiles, pins, search and the server\'s emoji work as in Slack. Voice channels are left out for now, and Discord direct messages stay in Messages.',
    'Stardust in Settings › Wallet: the Stardust row opens your Stardust on Monad\'s block explorer, and with another wallet connected the page now shows the Stardust of the wallet linked to your account, its transfers, the token and the bridge.',
    'Claude in its threads: each task in the Claude chat gets a reply in its own thread, where Claude posts how it is going as it works, then its answer. A line over the box says what it is doing now, or where the task waits in line.',
    'Stop or step in: stop a Claude task from the line over its thread, or write in the thread to cut its step short, and Claude reads your words at once.',
    'Claude online: the Claude chat shows Claude\'s own mark, and shows Claude online while one of your computers is ready to take tasks.',
    'Fixes: stopping a Claude task ends everything it started at once, so the tasks after it no longer wait behind it.',
  ]),
  ReleaseNotes('0.13.52', '2026-12-09', [
    'Stardust in your wallet: your Stardust now lives in your Uplink wallet on Monad\'s testnet, which links itself. Shop items, VPN data and sending Stardust are signed by your wallet, and Uplink pays the fees. Stardust you had before shows as locked until a wallet is linked, then moves over by itself. Not yet on iPhone.',
    'Stardust on Monadscan: see your Stardust transactions, the token and its contracts from Settings › Wallet.',
    'A Claude chat: give Claude tasks about your code from a chat on any of your devices. Each runs on your computer with your Anthropic API key (Settings › Claude), in a thread of its own; it asks when it needs you, and opens pull requests or releases only when you let it.',
    'Fixes: a circle with no banner keeps its header as tall as one with a banner, and a room holds hundreds of people at once.',
  ]),
  ReleaseNotes('0.13.51', '2026-12-09', [
    'Paid circles: charge Stardust to read your circle, once for life or for a number of days, or a little for each post members make in its chat spaces. Set prices in Circle settings › Paid; members pay from their Uplink wallet, and you can let anyone in free. On Monad\'s testnet for now. Not yet on iPhone.',
    'Members of Telegram groups: the members button in a group chat\'s header lists who is in it, owners and admins first.',
    'An invite code at sign-up: enter a friend\'s code under your username as you make your account.',
    'Fixes: TL;DR\'s bar sits clear of an Android phone\'s status bar, and merged chats send pictures and files and show texts\' attachments.',
  ]),
  ReleaseNotes('0.13.50', '2026-12-09', [
    'Summaries and replies on your device: TL;DR sums up each conversation and suggests three replies, made on this device by Qwen, a small AI model you download once (1.1 GB) from TL;DR or Settings › Messages. A slim bar at the top shows how far it has got. Nothing is sent anywhere. Not yet on iPhone.',
    'One person, one chat: mark someone\'s Telegram, Discord, Instagram and Uplink chats as the same person, and they show as one conversation in Messages. Choose where your next message goes from the dropdown above the box.',
    'Notes shows your note: the Notes row in Messages previews a few lines of your note, formatted as you wrote it.',
  ]),
  ReleaseNotes('0.13.49', '2026-12-09', [
    'Online in Slack too: while you\'re using Uplink with your status on Online or Busy, Slack shows you as active in every workspace you\'re signed in to. Put Uplink away, or set yourself Away or Invisible, and Slack lets you go away as it does on its own.',
  ]),
  ReleaseNotes('0.13.48', '2026-12-09', [
    'Alert cards from Slack apps: a bot\'s message now shows its details under it as Slack does, with its colour, title, fields, footer and link buttons. When an alert resolves, its card changes in place.',
    'Slack chats in their workspace: a Slack workspace\'s channels and direct messages are under its face on the rail, and no longer mixed into Messages or its unread count. Search and Archive still find them.',
  ]),
  ReleaseNotes('0.13.47', '2026-12-09', [
    'Slack workspaces on the rail: each Slack workspace you\'re signed in to has its own face next to your circles, with its unread and mention counts.',
    'A workspace laid out like a circle: its channels and direct messages, Browse channels to find and join any channel, People with who\'s online and each profile, Search across the workspace, pins and custom emoji.',
    'Several Slack workspaces at once: add another from a workspace\'s menu; signing out of one leaves the rest.',
    'Edit your Slack messages: change what you sent from the message\'s menu, and pin messages to a channel.',
  ]),
  ReleaseNotes('0.13.46', '2026-12-08', [
    'Earn Stardust: a short guide with two tabs. Invite friends walks through your code and what each friend brings; Your wallet links your Uplink wallet so Stardust can be withdrawn to it. Open it again from the Stardust sheet.',
    'Invite card on Friends: your invite code and invite link at the top of the Friends page, each copied with a tap.',
    'Wallet in Settings: your Uplink wallet and connecting another now have their own place in Settings, next to VPN.',
    'VPN signs once: your wallet signs only the first time you turn the VPN on. After that it connects without asking.',
  ]),
  ReleaseNotes('0.13.45', '2026-12-08', [
    'Invite friends: share your code from the Stardust sheet. You get 50 Stardust when a friend joins with it, 200 more once they\'ve been active for 15 days, and 500 when they verify their phone number.',
    'Stardust waiting for you: a new account\'s welcome gift now shows from day one, locked, with the days left until it\'s yours to spend or withdraw.',
  ]),
  ReleaseNotes('0.13.44', '2026-12-08', [
    'Why the VPN needs a wallet: Settings › VPN now says why, shows your wallet\'s QR code, and makes clear it all runs on test coins on Monad\'s test network, never real money.',
    'Withdraw Stardust sooner: the next 1,000 accounts to link a wallet skip the week\'s wait before Stardust can go to it. Your account and phone still need to be a month old.',
    'The guide, complete: the docs cover every feature now, and Uplink: The Complete Guide is a book to read on the site or on a Kindle.',
  ]),
  ReleaseNotes('0.13.43', '2026-12-08', [
    'VPN in the title bar: the globe beside the shield turns it on. Pick a city on the map, with every location and its flag, and only Uplink\'s own connections go through it, so your free 5 GB a month lasts.',
    'Uplink wallet built in: a wallet made from your account, with nothing to install, for MON and Stardust on Monad\'s test network. It signs for the VPN, and you approve every transfer.',
    'Stardust to your wallet and back: withdraw Stardust from Uplink as tokens in your Uplink wallet, or deposit them back to spend in the app, from the Wallet page.',
    'Notes is one note: a single Markdown note in a proper editor, the same on every device.',
    'TL;DR dashboard: the last 24 hours of your circles, DMs and chats, what you missed first. Turn it on with the switch under "Choose a conversation".',
  ]),
  ReleaseNotes('0.13.42', '2026-12-08', [
    'Relay map you can move: drag it, pinch or scroll to zoom, or use its zoom buttons, and Whole map to see everything again.',
    'Your relay on the map: a relay you host from a computer for your circles shows at your time zone\'s city, never your address. Turn it off under its settings.',
    'Home is the Uplink logo, larger and on its own.',
  ]),
  ReleaseNotes('0.13.41', '2026-12-08', [
    'Home: the Uplink button at the top of the navigation takes you back to your chats from anywhere, closing Settings, the archive, a circle or an open chat.',
  ]),
  ReleaseNotes('0.13.40', '2026-12-07', [
    'Chat list in order: a reply inside a Slack thread no longer moves its channel to the top, and a new message in the conversation you have open goes above the chats you just read.',
  ]),
  ReleaseNotes('0.13.39', '2026-12-07', [
    'Chats that match on every device: when your phone and computer are on different relays, the messages, read marks, profile, vouches and calls of one now reach the other. Update both to this version.',
    'Your relays on the map: relays you added by hand, and a circle\'s relay hosted at home, show on the relay map as a diamond where they say they are.',
    'Members on a folding phone: on an unfolded Galaxy Z Fold, a circle\'s members open over the chat instead of squeezing in beside it.',
  ]),
  ReleaseNotes('0.13.38', '2026-12-07', [
    'Privacy behind one shield: on a computer, the title bar has one shield where the IP mask, Tor and relay buttons were. Click it for Mask my IP address and Route through Tor, each a switch, and the relay map. The shield turns green while your address is hidden.',
  ]),
  ReleaseNotes('0.13.37', '2026-12-07', [
    'Updates when they\'re needed: when a version of Uplink is too old to keep working with Uplink\'s relays, it says so and updates before you go on, instead of quietly losing messages. Computers now look for a new version every hour.',
  ]),
  ReleaseNotes('0.13.36', '2026-12-07', [
    'Notifications that say who wrote: with Uplink closed on Android, a friend\'s message shows their name, their picture and what they wrote, with Reply, Mark as read and Mute. Before, it said only "New message".',
    'Every unread message in a notification: a friend\'s notification lists all their unread messages, not only the newest.',
    'Reply from a notification: a reply typed on a friend\'s notification is sent with Uplink closed. Before, it waited until you opened the app.',
    'Notifications on a Mac: a friend\'s message, or a text on your paired phone, shows who wrote and what while Uplink is behind another window. Click it to open the conversation.',
    'Message sound for friends: on a computer, a friend\'s message plays the new-message sound, as a text does.',
    'Business chats over RCS: a business that writes through Google Messages is one conversation under its name. Before, it could appear two or three times in your list, each named by an id.',
    'Space messages that reached nobody: in a circle\'s space, what you wrote sometimes reached no one while you still saw everyone else\'s messages. Uplink\'s relays are fixed.',
  ]),
  ReleaseNotes('0.13.35', '2026-12-07', [
    'Dock count that wouldn\'t clear: on a Mac, the dock icon counts only what your navigation shows. Unread conversations in the archive no longer leave a number there that Mark all read can\'t clear.',
    'New message in an archived chat: it brings the conversation back to your list when it arrives through Google Messages (RCS, or any text while Google Messages is your default app), and in your chats with friends on Uplink. Before, it stayed in the archive unread.',
  ]),
  ReleaseNotes('0.13.34', '2026-12-07', [
    'Start over with new keys: if you think a device of yours was copied, Settings › Security makes you new keys and recovery words, tells your friends and circles, and moves your files across.',
  ]),
  ReleaseNotes('0.13.33', '2026-12-07', [
    'Big drives for circles\' files: a relay keeps at most 100 GB for history and 50 GB for held DMs, and gives the rest of its drive to its circles\' files.',
  ]),
  ReleaseNotes('0.13.32', '2026-12-07', [
    'Your relay\'s grants kept up to date: the relays you host or manage get their circles\' grants as Uplink starts and whenever they change, with Host Relay closed.',
    'Every drive on a relay on another device: setting up a home server offers each drive plugged into it, its whole size, not 100 GB at most.',
  ]),
  ReleaseNotes('0.13.31', '2026-12-06', [
    'Relay offers in the circle: a circle relay offered, accepted or withdrawn is said in the circle\'s system space, named by its host.',
    'Circles for a relay on another device: the first circle you turn on for it is kept and offered. Before, nothing happened.',
    'Pairing a relay on another device: its name and code pair it as well as its link, and the server says to paste the link.',
    'Relay setup ends on Save where the relay is already running, not Start relay.',
  ]),
  ReleaseNotes('0.13.30', '2026-12-06', [
    'Circle relay storage: a relay you host for your circles adds its room to their Files spaces, and keeps their files.',
  ]),
  ReleaseNotes('0.13.29', '2026-12-06', [
    'Relay offered to your circles: each circle you turn on in Settings › Host Relay gets an offer in its chat, accepted at once where you\'re its owner or an admin, and its members start using your relay. Turn one off and the offer is withdrawn.',
    'Relay dashboard: Host Relay fits on one screen, with its state at a glance, the numbers in a grid, each circle\'s offer marked, and the limits behind Edit.',
    'Relay left waiting: when the relay is set to run in Uplink Relay and Uplink Relay isn\'t open, Host Relay says so and runs it in Uplink with one press.',
  ]),
  ReleaseNotes('0.13.28', '2026-12-06', [
    'Host a relay for your circles: Settings › Host Relay gives the circles you choose some of your drive and your connection. It keeps a month of their chats, carries their messages and files, and no member sees another\'s address.',
    'Uplink Relay: on a Mac, the relay keeps running in the menu bar with Uplink closed. Download it from Settings › Host Relay or satellite.im.',
    'Relay on a server: run the same relay on a Linux server or a NAS, behind a home router too, and manage it from Uplink by pairing.',
    'Circles when relays are down: if none of Uplink\'s relays answer, a circle\'s members still reach each other through their circles\' own relays.',
    'Relay for everyone: a relay you host can also help everyone on Uplink, not only your circles.',
    'Blend messages delivered: a blend\'s messages sent from the host\'s phone reach everyone again.',
  ]),
  ReleaseNotes('0.13.27', '2026-12-06', [
    'Chats on another relay: a circle or space chat keeps sending and receiving after Uplink moves to another relay, by itself or because you chose one, without starting the app again.',
    'Pictures to friends on other relays: pictures, files, Stardust, calls and circle invites reach a friend on another of Uplink\'s relays.',
  ]),
  ReleaseNotes('0.13.26', '2026-12-06', [
    'Title bar on Windows: the Windows app has the Mac\'s title strip, with back and forward, the relay and its ping, Tor, IP masking, Stardust and Share feedback, and its own minimise, maximise and close buttons.',
    'Fastest relay: Uplink moves to the fastest of its relays by itself, unless you chose one or run your own.',
    'Eleven more relays: Seoul, Singapore, Toronto, London, Amsterdam, Stockholm, Tel Aviv, Mexico City, Madrid, Paris and Santiago join Uplink\'s relays, twenty in all.',
    'Real map: the map of Uplink\'s relays in Settings › Routes and in the title bar is drawn from real map tiles, flat, served from Uplink\'s own server.',
    'Relay map opens: on a Mac, pressing the relay in the title bar opens its map again, now with a Relay settings row.',
  ]),
  ReleaseNotes('0.13.25', '2026-12-06', [
    'Missed messages fetched: circle and space messages that never reached a device on another of Uplink\'s relays are fetched once after updating.',
    'Safety numbers: compare a sixty-digit safety number with any friend by username, in person or by scanning their code on Android, and mark them as verified.',
    'Post-quantum circles: each new circle key is handed to members\' devices under ML-KEM-768 as well as P-256, so a circle recorded today can\'t be opened later by a quantum computer. Devices on older builds or set to Standard still get P-256.',
    'Circle files sealed: files added to a circle\'s Files space are sealed under the circle\'s weekly key, so someone removed from the circle can\'t open new ones. Members on builds from before 0.13.23 won\'t see newly added files until they update.',
    'Relay map in the title bar: on a Mac, pressing the relay and its ping in the title bar opens a map of Uplink\'s relays with each one\'s ping; press one to move to it, or take the pill off the title bar.',
    'Decorations kept: a circle shows the nameplate, name effect and frame each member last wore, even once they have left a space or are in another one.',
    'Update older devices: from 20 December, a device on a build from before 22 November, on an account with newer devices, stops reading new messages until it updates.',
  ]),
  ReleaseNotes('0.13.24', '2026-12-06', [
    'Circles across relays: whichever of Uplink\'s relays you and your friends are on, a circle shows who is online, its rooms and calls are shared, and usernames, souls and invites are the same everywhere.',
    'One network: files, circle pictures, souls and feedback reach Uplink\'s relay in Seattle from any of Uplink\'s relays, and signing in or sharing your add-me link works the same on all of them.',
  ]),
  ReleaseNotes('0.13.23', '2026-12-06', [
    'Circle keys renewed: every circle gets a new key each week, made by an owner\'s or admin\'s device, so a copy taken of a member\'s device stops reading the circle within about two weeks; owners and admins can also renew a circle\'s key at once from its Overview. Members on builds from before late November need to update to keep reading circles.',
    'A friend\'s new device: when a friend\'s account gains a device, their conversation says so, so a copied phone can\'t listen in unseen.',
    'Phone link keys: a computer and its phone agree a fresh key every time they connect.',
    'Hover delay: a message\'s reactions and actions come up once the mouse has rested on it half a second, not as it passes.',
    'Smaller status dots: the dot on your own face in the rail and on your profile card is smaller, and replying no longer makes the Mac\'s window flash.',
  ]),
  ReleaseNotes('0.13.22', '2026-12-06', [
    'Quicker updates: on a computer, updates come straight from Uplink\'s server even while Tor or a relay hop hides your address, in seconds instead of minutes.',
    'Relay map: Settings › Routes shows Uplink\'s relays on a map of the world, and while Tor or a hop is on, relays are timed through it so your address stays hidden.',
    'One network: Uplink\'s relays act as one, so a friend on any of them is named by their username alone and messages reach them from whichever relay you pick. Friends who had picked up a relay after their name lose it, and their conversation stays whole.',
    'Your own relays: add another Uplink relay by its address under Settings › Routes › Relay server, and move to it with a press.',
    'Reply quotes: the bar beside a quoted message is drawn cleanly at every corner, and the dots in the list of conversations are a little smaller.',
  ]),
  ReleaseNotes('0.13.21', '2026-12-06', [
    'Relay status: on the Mac a pill in the title bar shows the relay you use and how quickly it answers; hover it to see every official relay and pick one, and Settings › Routes › Relay server shows the relays as a web.',
    'Fresher conversation keys: your device makes a new key for your chats every 6 hours instead of once a day, so a copy taken of it stops opening new messages sooner.',
    'Bigger status dots: the dots on faces are about twice as big and grow with each face, a little smaller in a circle\'s members list.',
  ]),
  ReleaseNotes('0.13.20', '2026-12-06', [
    'Routes in settings: Settings › Routes is one short page like Security\'s, a summary at the top and a switch for each way of reaching people, with each one\'s details on a page of its own.',
    'Faster post-quantum: sealing and opening post-quantum messages is about 25 times quicker where the app does it itself, on the web and on iPhone.',
    'Weekly circle keys: a circle hands its new keys to a mailbox your device makes anew each week, so a copy taken of your device stops getting them.',
    'Smaller status dots: the dots on faces are a sixth smaller and all one size, and offline is a plain grey dot with no outline.',
    'Tor bubble: on the Mac the Tor onion in the title bar looks like the Mask my IP bubble beside it, ringed in the warning colour only while it connects or can\'t.',
  ]),
  ReleaseNotes('0.13.19', '2026-12-05', [
    'Connected again: the app reaches its relay again on every phone and computer. Since 0.13.15 it gave up at once with "The relay server could not be reached", so nobody showed as online and messages to friends and spaces didn\'t go.',
  ]),
  ReleaseNotes('0.13.18', '2026-12-05', [
    'A month in spaces: a circle\'s space keeps up to a month of messages on your device, there again after a restart, and the relay keeps a month of them for you too.',
    'Quicker catch-up: coming back to a space, the relay hands over only what you missed since you were last there, not all it keeps again.',
  ]),
  ReleaseNotes('0.13.17', '2026-12-05', [
    'Post-quantum encryption: in Settings › Security › Encryption method, messages can be sealed with ML-KEM-768 beside today\'s encryption, so what is recorded now stays closed even to a quantum computer later. Each message is about 1.1 KB bigger for each device it goes to, and the page says what it costs.',
    'Security in Settings: the encryption method, Mask my IP address, the app lock and encryption have a page of their own, and Privacy keeps usage sharing, blocked people, reports and archived chats.',
    'Faster nameplates: chats where nameplates and profile frames show scroll smoothly, each one drawn once and reused rather than again for every message.',
    'Nothing lost in spaces: a message written in a circle\'s space while the relay was out of reach goes when you are back, and coming back fills in what you missed.',
    'Longer catch-up: a device you add gets the last 30 days of your messages from your other devices, up from 14, and keeps the keys to open messages that waited weeks.',
  ]),
  ReleaseNotes('0.13.16', '2026-12-04', [
    'Claude in threads: in a circle, Claude answers a question in a thread under it instead of a run of messages in the chat.',
    'Messages in sync: what you send on your phone reaches your computer, also when the relay was out of reach as you sent it, and a computer paired with your phone gets the key it needs to show your own messages.',
  ]),
  ReleaseNotes('0.13.15', '2026-12-04', [
    'Hide from your relay: in Settings › Privacy › Mask my IP address, "Hide it from your relay too" sends your connection through Tor or through another relay, so not even Uplink\'s relay learns your network address.',
    'Fewer leaks: usage counts and wallet lookups go through the relay, and calls no longer ask Google\'s servers where you are.',
    'satellite.im: Uplink\'s links, downloads, docs and relay now live at satellite.im. Links made before still work.',
    'Call views: a view button in a call picks Automatic, Grid, Speaker or Faces, and the call screen is black so the people in it stand out.',
    'Clearer Mac calls: echo cancelling is back, choosing a microphone or speaker no longer cuts a call\'s sound, and calls play at 48 kHz.',
    'Bluetooth calls: on a Mac, a call says when a headset has dropped to its phone-call sound, with one press to use the Mac\'s own microphone; on Windows, Settings explains what "Lower other sounds in calls" can do.',
    'Plugins in Settings: the Marketplace is now Settings › Plugins, Archive is a row at the foot of Messages, and the rail\'s rings show their names as tips when you hover.',
    'Smaller status dots: online, away and busy dots are a third smaller and sit at the bottom right of a face, with a chat\'s network logo tucked behind that slides out when you hover.',
    'Hover bar: a message\'s reactions bar sits beside its bubble, at the top right of a message received and the top left of one sent.',
  ]),
  ReleaseNotes('0.13.14', '2026-12-04', [
    'Mask my IP address: turn it on in Settings › Privacy, or press "Not masked" at the top of the window on a Mac, and calls and direct links with friends go through the relay too, so nobody you talk to learns your network address.',
    'Private link previews: the page and picture of a link in a message are fetched by Uplink\'s relay, never by your device, so whoever sent the link can\'t learn your address from it.',
  ]),
  ReleaseNotes('0.13.13', '2026-12-04', [
    'New circle key on removal: when someone is banned or kicked from a circle, it gets a new key, so they can\'t read what is said after they leave.',
    'Rail icons: the marks in the navigation rail are round with a softer ring, and a circle\'s picture has no line round it.',
    'Fixes: in Arabic, Hebrew, Persian and Urdu the bar beside a quote or a mention is on the side the words start from.',
  ]),
  ReleaseNotes('0.13.12', '2026-12-04', [
    'Edit a message: a pencil on your own message when the mouse is over it, or press Up in an empty box to change your last one. Every message has its actions at its top corner on a computer.',
    'Circles: drag spaces and groupings into place in the list, right-click the list to make a grouping (one can stand empty), and drag the members beside a circle wider or narrower.',
    'Menus beside the pointer: a right click on a computer opens its menu where you clicked, and a single space in a circle can be marked as read.',
    'Pin a message: a space\'s owner or an admin can pin one message over its chat for everyone.',
    'Thread cards: a thread under its message shows its newest reply, and opens at the newest reply.',
    'Music activity: if you turn it on, the song you are listening to shows beside your name.',
    'Emoticons: faces typed as letters, like :D and :P, become emoji.',
    'Android notifications: a friend\'s message has Reply, Mark as read and Mute right in it.',
    'Rail labels: each place in the navigation rail has its name under it.',
    'Network address: nobody in a call learns it unless they are your friend and Direct is on; the iPhone and the browser can call friends directly too.',
    'Bluetooth headphones: on a Mac, once you have been muted a few seconds the microphone is let go, so your headphones go back to full-quality sound.',
    'Wallet: the connect sheet names the wallets that work with it.',
    'Sidebar rows: the conversation under the pointer is a card with soft corners, with no lines between conversations.',
    'Fixes: pictures pasted on Windows show; a thread\'s ping can be marked as read; game activity no longer shows wallpaper apps; a friend\'s profile change no longer reads as a new message on Android; nameplates in a circle\'s members are a name\'s size; the online dot is larger; Share feedback is darker in a dark look; a hairline under every conversation\'s header; the rail\'s icons have their edges back; in Arabic, Hebrew, Persian and Urdu the lines between panes drag the right way and sit where the panes meet.',
  ]),
  ReleaseNotes('0.13.11', '2026-12-03', [
    'Faster downloads: a file from a Files space comes down several pieces at a time.',
    'Calls leave other apps alone: music and videos in other apps stay as loud as they were while you are in a call.',
    'Settings in nine sections: Me, Appearance, Messages, Privacy, This phone and About are each one page.',
    'Circles: a member sees only the circle settings they can change, and a circle opened on a computer shows its members beside it.',
    'Reactions in circles and groups are pills again, roomier, with larger emoji.',
    'Dates on older messages: a message from before today shows its day beside its time.',
    'Graphite is a step darker, and on Android the bar with the time is one colour.',
    'Two looks: Uplink and Sharp. Dial-Up and Runestone are gone; if you were using one, the app opens in Uplink.',
    'Fixes: no "New message" on your phone for what you sent yourself, or while a computer is signed in; links on Windows open in your browser; the Windows and Linux downloads are named Uplink; the message box keeps its height as you start typing, and its words can be chosen with the mouse; plugin and look files are .uplinkplugin and .uplinklook.',
  ]),
  ReleaseNotes('0.13.10', '2026-12-03', [
    'Graphite: the dark theme is a soft graphite instead of black. The rail, the list and the open page are each a shade of their own, with a line beside the rail.',
    'Sidebar rows: conversations and Settings run the full width of the list with a line under each, and the open one is marked with a bar at its edge. Toggles and the rail use a quiet grey unless you have chosen a bubble colour.',
  ]),
  ReleaseNotes('0.13.9', '2026-12-03', [
    'Replies on conversations with friends: Reply in a message\'s menu, a long press or a right click puts what you are answering over the box, as in circles.',
    'Notes to self: a chat with yourself at the top of Messages on every device you use, for words, links and files you want to keep.',
    'Large pictures: a picture in a conversation with a person shows large in round corners, and opens full screen with Copy and Save.',
    'Share files as a link: from a Files space, share a file or a folder as a link anyone can open in a browser, with a watermark, downloads on or off, a time it runs out, and who has looked.',
    'Run a relay, earn Stardust: keep a relay server of your own linked with Uplink\'s and claim it in Settings › Routes › Relay server.',
    'Wallet on Base and Solana: send and receive ETH, SOL and USDC on Base and Solana in a chat, beside Ethereum and Monad.',
  ]),
  ReleaseNotes('0.13.8', '2026-12-03', [
    'Share feedback: once you have sent five messages, a small strip over the compose box asks you to help improve Uplink. Press Share feedback or the cross and it goes for good.',
    'Block in one step: block an Uplink friend from their card, from your conversation\'s settings or from Contacts, and unblock them from Settings › Blocked.',
    'Hide the list of chats: on a computer, a toggle in the title strip beside Back and Forward puts the list away beside what is open and brings it back, as Cmd+\\ or Ctrl+\\ does.',
    'Human check: a chat from someone new now stays held until they answer, even when your other device sent the question, where it could slip into your messages and notifications.',
    'The Star Spine profile frame: from level 3 its spine starts at the core\'s middle, its top end hidden behind the Prismatic or Moonfae core.',
  ]),
  ReleaseNotes('0.13.7', '2026-12-03', [
    'The Orbit set: an Orbit frame round your picture and an Orbit plate behind your name, sold apart in the shop for 2,500 Stardust each, half the Galaxy plate\'s price. Level each up to add silver rails, a core, the orbit circling it and stars.',
    'One profile editor: edit your profile in a window over the app on a computer, or on the whole screen on a phone, with the look picker beside it when there is room.',
    'Profile effects over the whole profile card, down past what you can do under it. The Star Spine frame\'s spine is cut angular at both ends and stops a third short of the card\'s foot, its wings over it and under its core.',
    'Fixes from your feedback: the blend strip says "Blend chat with:", your own circle first; a computer that can\'t read a HEIC picture asks your phone for a JPEG; messages can be selected by dragging on a computer; Shift+Enter starts a new line in every composer; reactions in groups, circles and spaces are drawn as stickers.',
  ]),
  ReleaseNotes('0.13.6', '2026-12-03', [
    'The Star Spine frame: a new frame round your whole profile card in the shop for 5,000 Stardust, the galaxy running down its edge. Level it up to add the galaxy round the card, a core, wings and stars.',
    'Profile frames in the marketplace: a section of their own, each level shown on a small card, with Prismatic or Moonfae wings to choose from level 3.',
  ]),
  ReleaseNotes('0.13.5', '2026-12-03', [
    'The Lotus frame: a new profile picture border in the shop for 5,000 Stardust, built from the Galaxy plate\'s parts. Level it up to add its silver rail, its core, two pairs of wings opening from under your chin, and stars.',
    'Prismatic or Moonfae: choose the wings the Lotus frame spreads round your picture from level 3, as with the Galaxy plate.',
  ]),
  ReleaseNotes('0.13.4', '2026-12-03', [
    'Nameplates on profiles: the nameplate someone wears is drawn behind their name on their profile card, and their profile frame now goes round the whole card.',
    'Your look on every device: what your profile wears is kept for your account, so a device you sign in to later, or one that was off, wears it too.',
    'Nameplates in a space\'s chat: drawn a little smaller again, with the pictures and badges by each name a little larger.',
    'Profile picture borders: shown by messages in a space all the time. Turn them off in Settings › Appearance to see one only while you point at its picture.',
  ]),
  ReleaseNotes('0.13.3', '2026-12-03', [
    'Nameplates in a space\'s chat: the Galaxy plate is drawn smaller again, so it sits more lightly over the message, its wings still reaching toward the sender\'s picture.',
  ]),
  ReleaseNotes('0.13.2', '2026-12-03', [
    'Nameplates in a space\'s chat: the Galaxy plate is drawn a little smaller, with more room above and below it, so its wings no longer cover the message. They reach toward the sender\'s picture instead.',
  ]),
  ReleaseNotes('0.13.1', '2026-12-02', [
    'The Galaxy nameplate: a galaxy turning behind your name, in the Uplink or Filigree frame, for 5,000 Stardust. Level it up four times, each level adding a piece: silver rails, an orb, wings and sparkling stars. Choose its wings and its frame in Profile › Look.',
    'Nameplates in a space\'s chat: the plate someone wears is drawn behind their name over their messages, as it is in the members list.',
    'Nameplates for Stardust: the shop sells three now, Galaxy, Brackets and Squiggle. Any of the others you bought stays yours to wear.',
  ]),
  ReleaseNotes('0.13.0', '2026-12-02', [
    'Nameplates: a plate behind your name in a circle\'s members list, with a badge of its own and an effect round it. Sixty of them are in the shop for 500 Stardust each.',
    'Your look: on a computer, your profile opens a panel beside it where you wear or take off the nameplates, picture borders, name effects, banners, profile effects and frames you have, without going to the shop.',
  ]),
  ReleaseNotes('0.12.99', '2026-12-02', [
    'Threads: press a thread\'s replies line to open it beside the chat, at the window\'s end, and reply in it with the chat\'s own message box. In a space, files, stickers and voice messages go into the thread too.',
    'Threads from Slack, Google Chat and Matrix: a thread\'s replies are kept under their message as they are there, and Reply in thread sends your message into the thread.',
    'Emoji-only messages: one to three emoji on their own show much larger.',
    'Typing in a chat: a friends group names whoever is typing, never "You", and in a space you no longer see yourself typing.',
    'Contacts: the Contacts button\'s icon is a pair of people.',
  ]),
  ReleaseNotes('0.12.98', '2026-12-02', [
    'Back and Forward: arrows in the top bar of the Mac window step through the places you have been, as a browser\'s do. On any computer, Cmd or Ctrl with [ and ], or a mouse\'s side buttons, do the same.',
    'Share usage fixes: where you have left Settings › Share usage on, what Uplink sends is no longer lost when the app closes early or is offline, and it now says which page was open and which of the app\'s own buttons was pressed. It still never holds what you write, your files, or anyone else\'s name or number.',
  ]),
  ReleaseNotes('0.12.97', '2026-12-02', [
    'Reactions in a chat: rest your pointer on one for half a second to see who reacted.',
  ]),
  ReleaseNotes('0.12.96', '2026-12-02', [
    'Unread messages: what you read on one device is read on all your devices, conversations you have read no longer stay at the top of the list, and a chat is marked read only while Uplink is in front.',
    'Security fixes: Uplink on Windows and Linux installs an update only when it is signed with Uplink\'s own key, and the keys a computer keeps in files can be read by your account alone.',
  ]),
  ReleaseNotes('0.12.95', '2026-12-02', [
    'Claude fixes: the circle\'s owner can write @Claude land to put every fix Claude made onto main, and @Claude release to put out a new version of Uplink from their computer.',
  ]),
  ReleaseNotes('0.12.94', '2026-12-02', [
    'Profile picture borders in a chat show only while your pointer is over someone\'s picture.',
    'Blend fixes: another circle no longer looks like it joins and leaves a blend over and over.',
    'Uplink on Android: the app icon counts your unread messages, on launchers that show numbers.',
  ]),
  ReleaseNotes('0.12.93', '2026-12-01', [
    'Claude in a circle: it answers from the one device that pressed Answer from this device, not from every device on that account. Press it once again on the device you want answering.',
  ]),
  ReleaseNotes('0.12.92', '2026-12-01', [
    'Uplink on a Mac: the dock icon shows how many messages are unread. Fixed by Claude, asked for in Uplink\'s own chat.',
    'Claude in a circle: it shows as Claude alone, never with the picture or name effect of the computer answering for it, and only that one computer answers.',
  ]),
  ReleaseNotes('0.12.91', '2026-12-01', [
    'Claude in a circle: fixes asked for in chat use the circle\'s Anthropic key first, so an old Claude Code sign-in on the answering computer no longer stops them. Claude also wears its own mark now.',
  ]),
  ReleaseNotes('0.12.90', '2026-12-01', [
    'Claude in circles: Claude now writes as a member of its own, not as the person whose computer answers for it.',
    'Claude fixes: the circle\'s owner can write @Claude fix and what\'s wrong in any space, and Claude changes Uplink\'s code on their computer, on a branch of its own, and says what it did.',
    'LoRa on a Mac: when the board\'s port won\'t take its settings, Settings says to unplug the board and plug it back in, so messages go by radio again.',
  ]),
  ReleaseNotes('0.12.89', '2026-12-01', [
    'Settings › Routes is now on a Mac, Windows or Linux computer that runs its own account: switch the relay server, Direct, the local network and LoRa there, and choose your LoRa board.',
  ]),
  ReleaseNotes('0.12.88', '2026-12-01', [
    'LoRa radio: plug a Meshtastic LoRa board into your Android phone and Uplink takes it by itself, then looks for your friends on the mesh. When nothing else reaches them, messages go by radio, still sealed end to end.',
    'On a Mac or Linux computer, choose a LoRa board\'s port under Settings › Routes › LoRa board, or type the address of a board on your Wi-Fi, to reach friends by radio too.',
  ]),
  ReleaseNotes('0.12.87', '2026-12-01', [
    'Claude in circles: an admin gives Claude an Anthropic API key in Circle settings › Plugins, and anyone in the circle can write @Claude to ask it something. It answers in the chat, knowing what was said before.',
    'Claude and Notion: where a circle has Notion, Claude can read it, and check and file bugs and ideas on the circle\'s feedback board for you.',
    'Direct links your computer straight to your own devices and your friends\', with no server in between where it can, now on by default on Mac, Windows and Linux; switch it off in Settings › Routes.',
  ]),
  ReleaseNotes('0.12.86', '2026-12-01', [
    'Space settings: press and hold a space in a circle, or right-click it, for its own settings. Turn on Admins only there to make a voice space\'s call private.',
    'Remote control: in a call on one of your devices, the others show which device it\'s on and can mute, deafen, set its volume, leave, or switch the call to themselves.',
    'Updates: Uplink fetches new versions by itself and says when one is ready, with Relaunch now. On a computer it shows over the box you write in.',
  ]),
  ReleaseNotes('0.12.85', '2026-12-01', [
    'Shop: a featured piece at the top, a chip for each kind and one for what is yours, and every piece playing as it would on you. Spend your Stardust there.',
    'Profile picture borders now play for good, and show round your picture by your messages in a space\'s chat.',
    'Uplink on Linux: no extra title bar on tiling Wayland desktops such as Hyprland and Sway, thanks to iltumio.',
  ]),
  ReleaseNotes('0.12.84', '2026-12-01', [
    'Shop: eight profile picture borders and nine profile effects, 500 Stardust each. Each one plays for a while, settles down in its own way, and comes back.',
    'Voice spaces in a circle can be set to Admins only in its settings: everyone sees it with a lock, and only the owner and admins can join its call.',
  ]),
  ReleaseNotes('0.12.83', '2026-11-30', [
    'Shop: spend your Stardust on name effects. Open it from your profile, or by tapping your Stardust at the top.',
    'Twenty-three new name effects in the shop, 500 Stardust each: Prism, Embers, Nebula, Quantum, Ghost Trail, Gold Drip, Kaleidoscope, Holo Card, Shadow Clones, Spotlight, Hearts, Shards, Blue Flame, God Rays, Rainbow Flame, 1-Bit, Chroma Pulse, Moonlight, Sakura, Crystal, Velvet, Scanner and Demo Plasma.',
  ]),
  ReleaseNotes('0.12.82', '2026-11-30', [
    'Alpha cosmetic pack: now a gift to everyone. Open Profile › Look to put on the Space Station frames and the Ion Thruster name effect.',
  ]),
  ReleaseNotes('0.12.81', '2026-11-30', [
    'Ion Thruster name effect: fixed on phones, where the end of the name showed as a white block with no flame. The name is now white turning to the flame\'s blue, whatever your role\'s colour.',
  ]),
  ReleaseNotes('0.12.80', '2026-11-30', [
    'Alpha cosmetic pack: alpha testers are given a Space Station frame for their profile picture and their profile card, and the Ion Thruster name effect, a blue plume off the end of their name. Put them on in Profile › Look.',
    'Profile › Look always offers the profile picture border, the profile frame, the banner and the name effect; pieces from a pack you don\'t have show locked.',
    'Typing in a blend: Writing as moves to the end of the line while someone types, instead of sitting under the words.',
    'On a phone, swipe right anywhere on a page over the list to go back: a space, a circle, Settings, the Marketplace and Archived.',
    'The members list of a circle has the page\'s own black behind it on a dark look.',
  ]),
  ReleaseNotes('0.12.79', '2026-11-30', [
    'Typing: see when a friend, a group of friends or someone in a space is typing, just above where you write. In a blend, Writing as moves aside while they do.',
    'Stardust has a star of its own beside your count, in gold with a soft glow, that twinkles now and then and as you get more.',
  ]),
  ReleaseNotes('0.12.78', '2026-11-30', [
    'Usage sharing now says which page you\'re on in a chat, a circle or Settings, not just the home screen behind them, and which tab you tapped.',
  ]),
  ReleaseNotes('0.12.77', '2026-11-30', [
    'Souls are Stardust now, with ✨ beside your count. Everything you had is still yours.',
    'Everyone new starts with 1,000 Stardust, given as they choose their username.',
  ]),
  ReleaseNotes('0.12.76', '2026-11-30', [
    'New sounds throughout: one family of sleek, quiet tones for messages, invites, calls, muting and deafening, people joining, switching calls, push to talk and sharing your screen.',
    'Sharing your screen, and someone else starting or stopping theirs, now has a sound, as do push to talk and moving straight from one call to another.',
    'Fewer sounds you didn\'t need: reactions, copied codes, someone leaving and your computer finding your phone are quiet now. Settings › Sounds keeps the on switch and the loudness.',
  ]),
  ReleaseNotes('0.12.75', '2026-11-30', [
    'Signing up is two steps: pick a username, which is also the name people see, then write down your recovery words, or skip that and do it later.',
    'No password is asked when you sign up. Set one in Settings › Me whenever you want to sign in on another device with your username.',
  ]),
  ReleaseNotes('0.12.74', '2026-11-30', [
    'Usage sharing is more reliable: signing in on a new device no longer drops what was about to be sent, and the build checks we run on our own machines no longer count as people.',
  ]),
  ReleaseNotes('0.12.73', '2026-11-29', [
    'A circle\'s members open in a panel at the side: beside the chat on a computer, where it stays open while you use the circle, and from the right edge on a phone. Every Members button opens and closes the same panel.',
    'Setting up a new phone no longer starts by asking to be your texting app. You go straight to your username, and can turn texts on later in Settings › Texts.',
  ]),
  ReleaseNotes('0.12.72', '2026-11-29', [
    'A circle\'s members list has a new look: people who are on are grouped under their role with a count, everyone away is under Offline, and each person has a dot for on or away with their status beneath their name.',
  ]),
  ReleaseNotes('0.12.71', '2026-11-29', [
    'Battery: with the app out of sight, Uplink checks Bluesky, Mastodon, Teams, Google Chat and Discord every few minutes instead of every few seconds, and stops checking for scheduled messages and snoozes when there are none.',
    'With the app closed, a new message on Bluesky, Mastodon, Teams or Google Chat can take up to three minutes to notify. Signal, Telegram and Uplink\'s own messages arrive as before.',
  ]),
  ReleaseNotes('0.12.70', '2026-11-29', [
    'Fixed: on a computer, a message typed while your phone was away could blink out of the conversation for a moment as it was sent. It now stays in place until it shows as sent.',
    'Fixed: signing out with everything deleted could leave a Files space\'s list of files behind on the device. It is gone with the rest now.',
  ]),
  ReleaseNotes('0.12.69', '2026-11-29', [
    'No username yet? Uplink now asks you to pick one when it opens, in a drawer that says what a username is for. Choose Not now and it asks again in a week.',
  ]),
  ReleaseNotes('0.12.68', '2026-11-29', [
    'New to Uplink? A banner across the top invites you into the Alpha Testers circle, where the people testing the app talk. Join with one press, or close it and it won\'t ask again.',
  ]),
  ReleaseNotes('0.12.67', '2026-11-29', [
    'A circle\'s General chat now says when someone joins, with Wave beside it to welcome them. There is nothing to set up. To greet in another space, or not at all, choose it in the circle\'s settings under Welcome.',
  ]),
  ReleaseNotes('0.12.66', '2026-11-29', [
    'Fixed: someone\'s profile in a space offers Add as a friend even when they are not in the space just then. It used to offer it only while they were there.',
    'Usage sharing now works on computers too, with your username, as it does on phones. Turn it off in Settings › Share usage.',
    'Fixed: a circle\'s picture could look blurry, most of all a round logo with clear corners seen in the circle\'s settings on a computer. It is drawn sharp now. If yours still looks soft in a browser, choose the picture again.',
  ]),
  ReleaseNotes('0.12.65', '2026-11-29', [
    'Usage sharing: Uplink now tells us which buttons you press and which pages you open, with your username, so we can see what\'s used and what\'s confusing. Never what you write, your files, your contacts or anyone else\'s name. Turn it off in Settings › Share usage.',
    'Circles can greet new members: choose a space in the circle\'s settings, and when someone joins it says so there, with Wave beside it to welcome them in your own name.',
    'Press and hold, or right-click on a computer, for a menu on circles, spaces, conversations, people and more.',
    'Fixed: the arrow at the top left of a circle goes back to your conversations again.',
    'Linux: Uplink starts on Ubuntu 24.04.',
  ]),
  ReleaseNotes('0.12.64', '2026-11-29', [
    'A blend invite is a link that opens in the app now: tap it on Android, or open it from its page on a computer, and choose which of your circles to bring in. Pasting it into Join a circle by link works too.',
    'Inviting a circle into a blend is one drawer: bring in another circle of your own with a tap, send a friend an invite in the app, or share a link or its QR code. Invites still waiting show who they went to, and lapse after a week.',
    'A blend\'s chat shows the circles sharing it in a strip under its name. Tap the strip for the blend\'s drawer: who is here from each circle, inviting, leaving, and which circle you write as when you are in more than one.',
    'A blend\'s chat says when a circle joins or leaves, and its members are listed by circle.',
    'Fixed in blends: Invite people gave out a link that could read nothing there, and a circle taken out could keep writing to nobody. Invite people now adds to your own circle or invites another one, and a circle that is out is told so.',
    'Sharing a space is called Open to blend everywhere, and the space keeps its usual mark until another circle has joined the blend.',
  ]),
  ReleaseNotes('0.12.63', '2026-11-29', [
    'Blends: share any space with other circles. Its admins turn Blend on in the space\'s settings and send another circle an invite; that circle\'s admins paste it under New space › Join a blend. Up to eight circles share one chat and one call.',
    'In a blend every message, and everyone in its call, carries a tag in their circle\'s colour with its name, so you can see which circle each person is in it from.',
    'A blend wears its own mark, three overlapping circles of red, green and blue light, in your circle\'s list and over its chat.',
    'Each circle\'s admins can moderate their own people in a blend, and the host circle\'s admins everyone. When a circle leaves or is taken out, the blend gets a new key, so it reads nothing said after.',
  ]),
  ReleaseNotes('0.12.62', '2026-11-28', [
    'The wallet opens as a drawer over your chat, with Send, Request and your address up top and your coins grouped by network.',
    'ETH, MON and USDC each have their own icon, and USDC wears a small Ethereum or Monad badge so the two are easy to tell apart.',
  ]),
  ReleaseNotes('0.12.61', '2026-11-28', [
    'A wallet in the message bar of a chat with a friend, once Wallet is added: your balances on Ethereum and Monad, what you and your friend have sent each other, and Send, Request and Share my address.',
    'Ask a friend for coins: a request card in the chat they pay with one press, with the coin, amount and address filled in. It says Paid once they have.',
  ]),
  ReleaseNotes('0.12.60', '2026-11-28', [
    'Wallet can now connect: add it in the Marketplace, connect MetaMask or another wallet, and send to a friend from your chat. Your wallet asks you before anything is sent.',
    'Wallet sends USDC too: USDC on Ethereum and USDC on Monad, always named with their network so they can\'t be mixed up.',
    'Your wallet\'s page has How to receive: which network to choose when you withdraw from an exchange, and why USDC on Ethereum and USDC on Monad are kept apart.',
  ]),
  ReleaseNotes('0.12.59', '2026-11-28', [
    'A new Wallet plugin in the Marketplace: send Ether and Monad to a friend from your chat, from a wallet you already have, like MetaMask. Connecting a wallet isn\'t switched on yet in this update.',
    'With no conversation open, the Uplink logo beside your list stands still.',
    'Circles: messages and calls sealed with a key that was taken out of use are no longer taken in.',
  ]),
  ReleaseNotes('0.12.58', '2026-11-28', [
    'With no conversation open, the pane beside your list shows the Uplink logo turning, as large as on the loading screen, where it showed a small still mark (a ghost on a computer).',
    'Your picture fills its round face in a call, under the ring that lights up as you talk, where it was a square cut flat inside it.',
  ]),
  ReleaseNotes('0.12.57', '2026-11-28', [
    'The launch splash plays the Uplink logo all the way round once as the app opens, on your phone and your computer, where it often went part way through.',
    'What\'s new comes up again after an update: the last two updates didn\'t show their notes, and Settings › About named the wrong version.',
  ]),
  ReleaseNotes('0.12.56', '2026-11-28', [
    'Discord, Slack, Messenger and Instagram signed in on one device now reach your other devices, even one where the network was off only because it had never been used there.',
    'Discord and the other networks: a sign-in that fails to reach a device is tried again by itself, where it stayed at Sign in.',
  ]),
  ReleaseNotes('0.12.55', '2026-11-28', [
    'Pictures from Discord, Slack, X, Messenger, Instagram, LinkedIn, WhatsApp and Matrix come through whole: one that was still loading could fail with an error about renaming a file, or arrive broken.',
    'Your souls open over the whole app from the sidebar on a phone, where they were squeezed into the sidebar.',
    'A file added to a Files space reaches the synced folder on your computer within moments, without opening the space first.',
    'Scrolling a chat with pictures in it no longer jumps: a picture keeps its place as you scroll away from it and back.',
  ]),
  ReleaseNotes('0.12.54', '2026-11-27', [
    'A loading splash on your phone: the Uplink logo turns on the screen for a moment as the app opens, then fades away over the app. Open the app from a notification, a link or something shared into it and it steps aside sooner.',
    'The launch splash on a computer: the logo is about twice as large and turns while the app looks for an update, where it stood still.',
    'Where your device is set to reduce motion, the splash shows the logo still.',
  ]),
  ReleaseNotes('0.12.53', '2026-11-27', [
    'On a computer, the launch splash shows the Uplink logo by itself, twice as large, where it sat in a black tile.',
  ]),
  ReleaseNotes('0.12.52', '2026-11-27', [
    'Position a circle\'s picture and banner: choose one in Circle settings and a window opens to drag it and make it larger, round for the picture and wide for the banner, as your own profile picture has.',
    'Circle pictures are sharp: the picture and the banner everyone sees at once are several times larger than they were, and the part you chose also goes up at the picture\'s own size, so it stays sharp on a large screen. Choose a circle\'s picture or banner again to get the sharper one.',
    'Your picture stays where it is: setting a banner from a computer used to move the file you chose out of its folder into the app\'s own. It is left alone now.',
    'A picture that can\'t be used says why: a file that isn\'t a picture this device reads, a full-size copy that didn\'t reach the relay, or a circle you can\'t change, where it used to say only that it couldn\'t be used.',
  ]),
  ReleaseNotes('0.12.51', '2026-11-27', [
    'Uplink: Ghost Messaging has a new name. The app says Uplink everywhere now: on your home screen, in its own pages, and in what your phone or computer asks you. Your account, your chats, your friends and your settings are just as they were, and the people you talk to reach you as before.',
    'A new app icon: the Uplink logo, on your home screen, in the Dock, on the taskbar and inside the app.',
    'Uplink on a Mac: a copy that was already installed keeps its old name in Finder and the Dock until you rename it to Uplink in Applications. It goes on updating itself either way, and a fresh download is Uplink from the start.',
  ]),
  ReleaseNotes('0.12.50', '2026-11-27', [
    'Runestone comes with its textures: the look draws its buttons, windows and parchment from the Duckscape resource pack, and fetches it to this device by itself the first time you use the look. Choose another pack, or plain stone, in Settings › Appearance › Textures. Not in a browser.',
    'Textures for every look: Settings › Appearance has the packs of the look you are using, under the looks. Mist and Lamplight are Uplink\'s packs now and are chosen there, and a look keeps its pack while you use another.',
    'Four looks: Uplink, Sharp, Dial-Up and Runestone. Phosphor is gone, and so is Dial-Up\'s dark half. If you were using Phosphor, the app opens in Uplink with the bubbles you had before.',
  ]),
  ReleaseNotes('0.12.49', '2026-11-27', [
    'Discord, Slack, Messenger and Instagram signed in on one of your devices now sign in on the others too, including sign-ins made long ago, at start and every few minutes. A computer paired with your phone gets them from the phone. Sign out on a device and it stays signed out.',
    'People Here lists only who is in the call, and the faces in a call take your look\'s shape.',
  ]),
  ReleaseNotes('0.12.48', '2026-11-27', [
    'A new look, Runestone: dark stone windows, an old adventure game\'s square letters, pixel icons and emoji, and chats written on parchment. Choose it in Settings › Appearance.',
    'Runestone\'s textures: it can draw its buttons, windows and parchment from a resource pack, pixel art that players of the game it is modelled on have made. Choose one in Settings › Appearance › Textures and it is fetched to this device; with none the look is plain stone. Not in a browser.',
    'In the Dial-Up look the rail of circles is drawn, each circle a square button, where the rail used to be empty.',
  ]),
  ReleaseNotes('0.12.47', '2026-11-27', [
    'Eight more languages: Hebrew, Persian, Italian, Dutch, Polish, Ukrainian, Thai and Greek. Twenty-eight in all, in Settings › Language.',
    'In Arabic, Hebrew, Persian and Urdu the whole app is mirrored, right to left. A message written in another language keeps its own direction.',
    'In a voice channel in the sidebar, the face of whoever is talking has a green ring round it as well as the ripples.',
  ]),
  ReleaseNotes('0.12.46', '2026-11-27', [
    'A chat\'s last line in the list is its newest message again. Since 0.12.44, beside Google Messages, some incoming messages were left out of the list, so a chat could show an older text there, or be missing from it.',
    'Reading a chat doesn\'t move it: one you open from the top of the list stays where it is while you\'re in the app. A new message still takes its chat to the top, and the list is put back in order when you leave the app, switch tabs, search, or pull it down.',
    'The list opens steadier: unread chats are at the top from the first moment, where they used to arrive a few at a time, and opening or closing a chat no longer reads every conversation again.',
    'Keyboard shortcuts: next chat and previous chat follow the order on screen.',
    'Texting someone new works beside Google Messages, where New chat used to say it couldn\'t open the conversation.',
    'Eight more languages: Hebrew, Persian, Italian, Dutch, Polish, Ukrainian, Thai and Greek, twenty-eight in all. Hebrew, Persian, Arabic and Urdu are still laid out left to right for now.',
  ]),
  ReleaseNotes('0.12.45', '2026-11-26', [
    'Uplink speaks twenty languages: Arabic, Bengali, Chinese, English, French, German, Hindi, Indonesian, Japanese, Korean, Marathi, Portuguese, Russian, Spanish, Swahili, Tamil, Telugu, Turkish, Urdu and Vietnamese.',
    'Language has a section of its own in Settings: Automatic follows your device, or choose one.',
  ]),
  ReleaseNotes('0.12.44', '2026-11-26', [
    'Uplink speaks Spanish: Settings › Appearance › Language. Automatic follows your device\'s language. Names, counts and other words the app puts together as it goes are still in English for now.',
    'Pictures from Google Messages show as pictures, not "Attachment", and a chat\'s last line in the list is the message it really ended on.',
    'Groundwork for circles to change their key when someone is removed: your device can now take and read a new key. Nothing changes yet; it is switched on in a later version.',
  ]),
  ReleaseNotes('0.12.43', '2026-11-26', [
    'The chat map goes all the way to the message you press, however far back, in one go, and stays on it while pictures load. Hold it and draw along it with a mouse or a finger: up goes to older messages. It looks as it did, and runs smoother.',
    'A message that arrives while you read far back no longer moves what you are reading.',
    'A friend\'s call can ring an Android phone even when the app is closed: Settings › Notifications › Ring when the app is closed.',
  ]),
  ReleaseNotes('0.12.42', '2026-11-26', [
    'Smarter replies: where your device has a small AI model of its own (Smart Reply on Android, Apple Intelligence on a Mac or an iPhone), the replies over the composer read the conversation, not just the last message. Nothing leaves the device.',
    'Summarize: when a lot came in at once, a tap over the composer sums it up in a sentence, by the same on-device AI model.',
    'Summaries of unread conversations in the list now work on a Mac with Apple Intelligence too.',
    'A shared screen carries the computer\'s sound on a Windows PC or a Mac, and whoever watches can set how loud it is.',
    'On a relay server of your own: invite and add-me links say which relay they are on, a paired computer follows the phone\'s relay, and Settings › Routes says which route each conversation is on.',
    'Fixes to the local network route (still off until you switch it on in Settings › Routes), so a misbehaving device on the same network can\'t confuse it.',
  ]),
  ReleaseNotes('0.12.41', '2026-11-26', [
    'Recording a call on a Windows PC can include video, as on a Mac: everyone\'s cameras in a grid, or a shared screen shown large with cameras beside it. Only people who agreed to voice and video are shown.',
    'A recording\'s video keeps its true colours in every player: before, some players showed greens and pinks a different shade.',
    'Local network route, to try (Settings › Routes, off until you switch it on): devices on the same Wi-Fi or wired network find each other and send messages straight to each other, with no server and no internet. On Android, Mac, Windows and Linux.',
  ]),
  ReleaseNotes('0.12.40', '2026-11-26', [
    'The chat map follows the mouse smoothly, scrolls with the chat as a frame on what is on screen, and sits centred on the right when a chat is short.',
    'Hold on the chat map, with a finger or the mouse button, then move along it to go through the chat a message at a time.',
  ]),
  ReleaseNotes('0.12.39', '2026-11-26', [
    'The chat map keeps one size and scrolls along with the chat, and it magnifies like the Dock under your finger as you scroll over it, or under the mouse.',
  ]),
  ReleaseNotes('0.12.38', '2026-11-25', [
    'Threads open beside the chat on a wide window, and a single message can be snoozed: it comes back with a notification and a pin at the top of the chat.',
    'Make your own look: pick a font, save the look to a .ghostlook file and open one from a file, with its custom CSS if you like.',
    'Mini window on a Mac and a PC: put the call in a small window that stays above everything else, for games (Cmd/Ctrl+Shift+O).',
    'The add-me link opens a friend request on Linux and iPhone, and a link that starts the app is no longer lost on any platform.',
    'Sync a folder now follows deletions both ways (a removed file is set aside in .ghost-deleted, never erased) and a changed file replaces the old one.',
    'The web client at gogho.st/app has calls and Files spaces, and updates with each release.',
  ]),
  ReleaseNotes('0.12.37', '2026-11-25', [
    'Your profile picture, banner, name, status and links now reach your other devices when you change them, and a device that was closed catches up when it opens. Both devices need this version; set a picture you already changed once more.',
  ]),
  ReleaseNotes('0.12.36', '2026-11-25', [
    'Custom CSS: Settings › Appearance › Custom CSS takes styles of your own over the look you use. Anything that would stop the app being drawn or read is left out and listed.',
    'Text size is a slider from 80% to 150% and changes every word in the app, not only messages.',
    'Lists in messages: start lines with - or 1. and they are drawn as bullets and numbers. New shortcuts for strikethrough, spoiler and quote.',
    'Export a conversation as Markdown or JSON, with its pictures and files in a zip if you like. Spaces can be snoozed too.',
    'A shared screen in a call can go full screen, and you can pin anyone\'s video or screen to keep it large. Friend and group calls show a shared screen large too.',
    'On a stage, everyone sees how many are listening, in the call and in the circle\'s list.',
    'Your profile can wear a banner picture of your own and list up to five links you type yourself; friends see the links marked as your word.',
    'A vouch you give or take back shows on all your devices, and a small check sits by the name of anyone a friend of yours vouches for.',
    'Send to a chat in My files offers your friends as well as spaces, and on a computer a Files space can keep a folder of yours in step, as My files does.',
    'Linux: voice messages can be recorded, and the .deb copy installs its own updates when you press Install and restart.',
    'The add-me link opens the app on a Mac and a PC.',
    'The chat map swells under a finger held on it, or a mouse over it.',
  ]),
  ReleaseNotes('0.12.35', '2026-11-25', [
    'Lossless music from Spotify in a call, to try: with headphones on a Mac, an iPhone, a PC or an Android phone with a wired headset, the DJ\'s music plays with nothing taken out of it. Everyone else has it at high quality. The queue\'s page says which you have and why.',
    'Pop out a video call: leave a call with video or a shared screen for another chat and the picture stays over the app, in a corner you can drag it to. On Android, going home keeps it in picture-in-picture.',
    'Profiles wear a banner and a name effect; the avatar decoration, picture border and profile effect are gone, and your badge is chosen on the profile page.',
    'A video at full screen on a Mac no longer has the app\'s title strip over it.',
  ]),
  ReleaseNotes('0.12.34', '2026-11-25', [
    'Formatting shows as you type a message: bold, italic, strikethrough and code look the way they will when sent, with the symbols still there but faint.',
    'Two underscores around words now make them bold, in the message box and in sent messages: __like this__.',
    'In a circle\'s chat your own messages are under your name, not "You", and names are drawn in the name effect each person wears.',
  ]),
  ReleaseNotes('0.12.33', '2026-11-25', [
    'On a computer, clicking a voice space in a circle\'s list joins its call straight away. The space\'s menu, Open, reads its chat without joining.',
    'A small camera or screen mark shows beside anyone in a voice space who has their camera on or is sharing their screen.',
    'Choose your camera in Settings › Voice and video, and change it during a call from the camera button or your own video.',
    'Flip camera now sits on your own video and in the menu when you tap a video.',
    'On phones a video shows the whole camera picture in its own shape instead of a cropped strip.',
    'Full screen on a video fills the whole screen with just the video; Esc leaves it.',
    'HEIC photos show as pictures on Android, iPhone and Mac, and Ogg and Opus sound files that arrive in a text get the player.',
    'Chats on other networks that you have read stay read when you come back to the app, and are marked read on the network too.',
    'New message finds people on your linked networks as you type, such as Telegram contacts and Slack workspace members.',
    'Signing in to a network on one device now reaches your other devices, where the network allows it.',
    'The chat map is twice as big, and a group on another network is drawn as a circle\'s chat is.',
  ]),
  ReleaseNotes('0.12.32', '2026-11-25', [
    'Spotify is listed under its voice space in the circle, with the song and its cover, and ripples with the music there and in the call.',
    'Spotify\'s sound in a call is sent at three times the quality it was.',
    'On a Mac, a call no longer turns Spotify and other apps down as far as it did. Lower other sounds in calls, in Settings › Voice and video, brings that back.',
    'Whoever is talking has the same ripples everywhere: in the circle\'s list under a voice space, round a video in a call, and in a space\'s members.',
  ]),
  ReleaseNotes('0.12.31', '2026-11-25', [
    'Spotify for circles, a new plugin to try: in a voice space\'s call, someone on a Mac or a Windows PC with Spotify starts it, anyone who may speak adds songs by their link, and everyone hears them in the call, each at their own loudness. Turn it on in the circle\'s settings, under Plugins.',
    'Your own picture is sharp, and you crop it as you choose it. The earlier ones are kept to go back to, and the profile card at the rail\'s foot changes your banner and your badge.',
    'A link to a GIF or a picture shows the picture, moving, and links in a space\'s chat get preview cards.',
    'The chat map is smoother, and a wheel or two fingers over it or its list scroll the chat.',
  ]),
  ReleaseNotes('0.12.30', '2026-11-25', [
    'Your devices catch up with each other: a computer or phone that was closed now asks your other devices, each time it starts, for the messages with friends it missed.',
    'A friend made on one of your devices, and a circle joined on one, now reach your other devices within the hour, without signing in again.',
    'Your picture at the foot of the side rail, with how you are shown (online, away, busy), opens a card of quick profile settings.',
    'In a call over its chat on a computer, Share screen stands beside Leave where Chat was, and the chat is always shown.',
    'The Conversations widget on Android has no title, and each chat in it is drawn larger.',
  ]),
  ReleaseNotes('0.12.29', '2026-11-25', [
    'Notion for circles, a plugin: give a circle a Notion token in its settings, and links to Notion pages and boards open out under the message for everyone in it. Read the note in its settings about who can then see what.',
    'Send photos and files to a friend: the + in a chat with a friend offers Photos and Files, up to five at a time, sealed as your messages are.',
    'A map down the right edge of every chat: a line for each message, coloured by who sent it and longer where the talk was fast. Press it to go there, or hover over it (tap, on a phone) for the chat in stretches, each with faces and a line about it.',
    'Home screen widgets on Android: Unread, Conversations and People, each in several sizes.',
    'A file that comes with a text, such as a contact card or a PDF, can be opened, saved and shared.',
    'Messenger chats you have read should stay read after the app is closed and opened again.',
    'Going from one circle to another shows its list at once, and the people in a voice space\'s call line up with its name.',
  ]),
  ReleaseNotes('0.12.28', '2026-11-25', [
    'The list of chats shows grey rows at its foot while another network (Telegram and the like) is still starting, and where older ones are being read, so it no longer looks finished before it is.',
    'A chat on another network, and a space\'s chat, are drawn in grey until they have answered: each said "No messages yet" straight away, before anything was known.',
    'Earlier messages being read, a photo being fetched and the words of a file are grey shapes too, where a small arc turned.',
  ]),
  ReleaseNotes('0.12.27', '2026-11-24', [
    'A call is on the screen the moment you join, and says what it is still waiting for in a line above its people: Connecting… with the step it is on (the server, your microphone, each person), then Connected. The people already in it are drawn in grey until each is there, and leaving shows at once.',
    'Lists and chats draw their shape in grey while they load, a light passing over it, where a small arc turned on an empty page: your conversations, a chat\'s messages, the people you can write to, a folder of files.',
    'A fix for the Mac app freezing for a few seconds as a call is joined or left: it no longer waits for the microphone to start and stop.',
    'On a Mac, the top bar of the window shows the circle or conversation that is open, where it said Uplink.',
    'A space\'s call is drawn one way now: the other call layouts, and the switch between them in Settings › Developer, are gone.',
  ]),
  ReleaseNotes('0.12.26', '2026-11-24', [
    'Calls are easier on a phone\'s battery: the ripple on a face is measured in a lighter way, nothing is measured while the app is out of sight, and a phone left alone in a space with its screen off no longer keeps its microphone and sound running.',
    'A paired computer no longer has the phone send every space, circle and friend again every few seconds: the phone says nothing changed until something has.',
    'On a computer, a call over its chat has a Chat button beside Leave: press it to hide the chat and give the call the whole pane, and again to bring it back.',
    'Who is in a voice space\'s call is listed under the space in its circle, each with their picture and name, and a green ring on whoever is talking while you\'re in the call too.',
    'Unread conversations are at the top of the list, the newest first, then everything you\'ve read. Pinned ones stay above both.',
    'Performance, a new plugin in the Marketplace: a small bar under the title bar with how much of the processor and memory the app is using, a count of spikes, and a log you can copy.',
  ]),
  ReleaseNotes('0.12.25', '2026-11-23', [
    'Mark as read for a whole circle: open the circle\'s menu (its name, a long press or a right click) and choose Mark as read, and every space in it is read at once.',
  ]),
  ReleaseNotes('0.12.24', '2026-11-23', [
    'Voice spaces on a computer: in a call, the space shows the call in the top two thirds and its chat with the message box under it, and the circle\'s list beside it stays as it was, so you can move between spaces without leaving the call. Drag the line between them to make either bigger.',
    'Open spaces: the circle\'s list stays beside the floor, and the call\'s buttons are there once, at the floor\'s left foot. The box for the chat is at the right and looks like every other message box; New group is at the top right. The walls take the colour you chose for the app (purple where you chose none), shaded so they stand up, with a fainter glow on the floor.',
    'My files: a private drive for your Uplink account, under the search. Every device signed in to your account shows the same files, sealed so the server can\'t open them. Press and hold a file to send it into a space\'s chat.',
    'Sign in on a new computer or browser by scanning a code with your Android phone: choose Phone on the sign-in screen, then Settings › Me › Sign in a new device on the phone. Check the six digits match and unlock your phone, and the new device signs in with nothing to type.',
    'On a computer, My files can keep a folder of yours in step: new and changed files go both ways while the app is open. Syncing never removes anything, so a file you delete on one side comes back for now.',
    'Send souls to a friend: press + in a chat with a friend by username and choose Send souls. A card in the chat shows what was sent once the relay confirms it.',
    'Recording a call on a Mac can include video: everyone\'s cameras in a grid, or a shared screen shown large with cameras beside it. Everyone is asked once about voice and video, and anyone who agreed to voice only is shown by name, never on camera. New tonight and not yet tried in a long call: Record voice only is in the call\'s menu.',
  ]),
  ReleaseNotes('0.12.23', '2026-11-23', [
    'Open spaces show the chat on the floor: what people write comes up as bubbles for a few seconds, over the group its writer stands in or at the side, fainter the further away they are. A box at the foot of the floor writes to the chat.',
    'Open spaces stay in their own page: joining one leaves the list beside it as it was, with the call\'s controls over the foot of the floor. The walls take your accent colour, and the words saying how to walk fade once you have.',
    'Recording a call: opening a recording from a Files space or a space\'s chat now shows the mixer, with a track for each voice, instead of the video player. The player is one button away.',
    'Share screen on a Mac and a PC: its list of screens and windows now opens, and says what to do when there is nothing to share.',
  ]),
  ReleaseNotes('0.12.22', '2026-11-23', [
    'Open spaces have walls: the floor is a room now, with see-through walls in colour round its edges. The view stops at a wall, so you never look past the room, and you walk on up to it.',
    'Signing in on another phone, computer or browser now brings your conversations with friends from your other devices, the newest 300 messages of each, once one of them is open. Settings › Devices says when they went to a device, and which.',
  ]),
  ReleaseNotes('0.12.21', '2026-11-23', [
    'Calls connect faster between people on different versions: two people joining a space at the same moment, or one on 0.12.19, now connect in a couple of seconds instead of up to half a minute, and someone whose connection drops for a moment is connected again by itself.',
    'Open spaces open as their floor everywhere: on a computer, from the call\'s banner and from the Spaces page on a phone, and with any call layout chosen, where they showed as a normal call. The floor is there the moment you join, saying it is connecting until the call is in, and an open space\'s invite link now opens it.',
  ]),
  ReleaseNotes('0.12.20', '2026-11-23', [
    'Video in calls is squarer: on a computer every camera is shown 4:3, in every call layout, and the tiles grow to fill the window instead of coming out wide and short. A shared screen keeps its own shape.',
    'Open spaces: a new kind of space you walk around in. Everyone stands somewhere on a floor seen from above, and you hear people louder the nearer they stand. Walk with W A S D or the arrow keys on a computer, or press where you want to go. Make groups on the floor (a game, a chat, a film): inside one you hear everyone in it, and its circle grows as people step in. Choose Open space when you make a space.',
    'Microphones and speakers: the one you choose in Settings › Voice and video, or from the call\'s own buttons, is now the one a call uses, from its start and when you switch in the middle of it. Before, on a Mac every call took the system\'s own whatever you chose, and Settings listed only that one until you had been in a call; on Android a chosen microphone was never used. Choosing "The system\'s own" again now goes back to it, a chosen device that isn\'t plugged in says so while the call uses the system\'s own, and on a Mac the ring and the app\'s other sounds play through the speaker you chose.',
    'Lock the app: Settings › Lock the app sets a PIN, with your fingerprint or face where the device has it, and how soon the app locks. While it is locked, notifications hide their words.',
    'Flip camera: on a phone, a button beside the camera in a call switches between the front and the back camera.',
    'A call that moved to another of your devices: the device you left shows a note that stays, with Bring it back here.',
    'Recording a call: someone who says Include me while a recording is running is now in the mixer and in the file.',
    'Video in a call on a computer fills the call panel, where one person\'s video was a thin strip.',
    'Muting in a space: a lock marks someone muted for everyone and a crossed speaker someone muted for you, the locked microphone says why, and a moderator\'s mute holds for people who join later.',
    'One window on Windows and Linux: starting the app a second time shows the window already open, and two windows no longer take a call from each other.',
    'Replies on Discord, X, Messenger and Instagram show who and what they answer.',
    'Recording started and stopped lines show the app\'s icons everywhere they appear.',
    'Fixes: the iPhone player keeps its audio and subtitle choices, the auto leveler reaches the level it is aiming for, and the docs\' search handles a few words it used to garble.',
  ]),
  ReleaseNotes('0.12.19', '2026-11-23', [
    'Sign-ins synced from the browser extension now reach your other devices: the relay\'s answers were never passed on, so no device signed in with what the extension synced, and synced plugins never ran either (thanks, Kevin).',
    'Calls mend themselves: someone whose connection drops for a moment is connected again by itself, a connection that fails or gets stuck is offered again every couple of seconds, and two people joining at once no longer miss each other. Nobody has to leave and come back.',
    'Read stays read: a conversation read on a computer paired with your phone, or a chat on another network, no longer comes back unread after the app starts again.',
    'Your own conversations reach a device that has just opened: messages your other devices sent while it was closed are no longer dropped.',
    'Host a relay on this device (Settings › Routes, on a Mac, Windows or Linux computer, and on Android while the app is open): the same relay server gogho.st runs, for people on your network or over Direct, with an optional pass phrase. Off until you switch it on, and it says what whoever runs it can see.',
  ]),
  ReleaseNotes('0.12.18', '2026-11-23', [
    'Human check on computers: on a Mac, Windows or Linux computer, a first message from someone new on the networks you chose for it now waits out of Messages until they answer its question, as it does on a phone. Before, only phones asked, so strangers and bots got straight through on a computer.',
    'Direct, in Settings › Routes: your devices and your friends\' can link straight to each other, as a second route beside the relay server and a way to check what the relay says. It is off until you switch it on, and the page says how each link stands. Routes also lists the people you have reached this session and which route carried each.',
    'Your account key: Profile shows the key your account is known by, written as a did:key, with Copy and Share; a friend\'s profile shows theirs. Sign a statement turns a few words into a signed block you can paste anywhere to show an account elsewhere is yours, and Check a statement says whose a pasted one is. Anyone can check one with standard tools, without asking us.',
    'Vouch for a friend: on a friend\'s profile, Vouch for them to say the account is really them. A vouch lasts a year and can be renewed, or taken back whenever you like. A profile shows how many of your own friends vouch for someone, with their names on a tap, and never a count of everyone. You can hide the vouches you hold in Profile.',
  ]),
  ReleaseNotes('0.12.17', '2026-11-23', [
    'Remove a device: an iPhone or a computer with an account of its own now deletes everything of the account from itself when it is removed from the account (conversations, keys, recordings and the other networks\' sign-ins), and only when the removal carries the account\'s own signature: never because a relay was changed or lost what it kept. Where a relay doesn\'t know the device, Settings › Me says so and offers to list it again. Signing out says what stays on the device and offers to delete it all. Android phones, and computers paired with one, are as they were.',
    'Safer starts: if an iPhone or a computer with an account of its own can\'t read what it keeps when it starts, it now says so and starts nothing, instead of starting empty and later writing over your messages.',
    'Spaces: a message deleted while your device is catching up on a space\'s history now stays deleted, even when the deletion arrives before the message.',
    'Friends on other relays: each account now signs which relay is its home, so once relays pass messages to each other, people on different relays can be friends, added as @maya@relay.example. Our relay doesn\'t pass messages on yet; the add-friend screen and Settings › Routes say what crosses relays today.',
  ]),
  ReleaseNotes('0.12.16', '2026-11-23', [
    'Checking the relay: once a day, your devices ask the relay again who each friend\'s username belongs to, and check your own at sign-in. If the relay ever gives a friend\'s username to a different account, their card says so, calmly, and they\'re told: you\'re still talking to the friend you added. Settings › Routes shows what was checked.',
    'Add-me links carry the friend\'s key, so a link only ever adds the person who made it, whatever the relay says.',
  ]),
  ReleaseNotes('0.12.15', '2026-11-23', [
    'Friends are told apart by their keys: who a message is from, and where yours go, now come only from the key your records hold for that friend, never from the address someone else wrote. A group\'s admin could list a member under one of your friends\' numbers or usernames; their messages no longer land in your friend\'s conversation, and yours no longer go to them.',
    'Friend requests by username are checked with the relay\'s directory before they can be accepted, so a request can\'t borrow someone else\'s name; group members show under who your phone knows them to be.',
  ]),
  ReleaseNotes('0.12.14', '2026-11-23', [
    'Friends by username: when a message to one can\'t go (no connection, or a picture, which can\'t be sent to a friend by username yet), the conversation now says why and keeps what you wrote. Before, on Android, it was handed to texting, which kept the words unsealed with your texts and couldn\'t deliver them.',
    'Steadier connections: the relay no longer takes compressed messages, which closes a way one message could have stopped it.',
  ]),
  ReleaseNotes('0.12.13', '2026-11-22', [
    'Your own relay server: Settings › Routes can point the app at a relay you run yourself. It checks the address answers before switching, shows which relay is in use, and goes back to ours in one tap. People on different relays can\'t reach each other, and the docs say what else changes. The guide to running one is in the docs.',
    'Make it yours: build your own look from four colours in Settings › Appearance and share it as a short code, or paste a friend\'s. There\'s a Readable font for easier reading, too.',
    'Keyboard shortcuts: Cmd/Ctrl+K jumps to any conversation, Option/Alt+Up and Down move through the list, and Cmd/Ctrl+B, I and E format what you write. Search is now Cmd/Ctrl+F. Change any of them in Settings › Keyboard shortcuts.',
    'Voice messages from your computer: the Mac and Windows apps record voice messages in chats, spaces and the networks\' chats, no phone needed, and Windows plays them too. On Linux, the app now updates itself (install this version once by hand).',
    'Forward secrecy: messages between friends, and the copies your devices send each other, are now sealed with keys that each device changes daily and deletes after about two weeks. Someone who recorded them can\'t open them later, even with your recovery words. Friends on older versions still get your messages the earlier way. Circles aren\'t covered yet.',
  ]),
  ReleaseNotes('0.12.12', '2026-11-22', [
    'Stages in spaces: whoever manages a space can make its call a stage, where newcomers listen until brought up to speak. Listeners raise a hand to ask, the menu counts listeners and hands, and a stage holds far more people than an ordinary call.',
    'Formatting in messages: **bold**, *italic*, ~~strikethrough~~, `code`, quotes with "> " and ||spoilers|| that stay hidden until tapped. Choose words in a chat with a friend to make them bold, italic or code.',
    'Report a person or a message: press and hold a message, or open someone\'s profile card, choose a reason and add a note if you like. The report is sealed so only the reviewer can read it, and you can block them at the same time. Settings › Privacy lists the reports you\'ve made. Nothing you send is ever scanned.',
  ]),
  ReleaseNotes('0.12.11', '2026-11-22', [
    'Show me as: in Profile, choose Online, Away, Busy or Invisible. Friends see a green dot, an amber moon for Away or a red mark for Busy on your picture; Invisible shows you as offline while you keep chatting.',
    'Your add-me link: Profile has a gogho.st/add link and QR code of your own. Anyone who opens it or scans it is asked whether to send you a friend request.',
    'Threads in spaces and circles: long-press a message and choose Reply in thread to talk about it on its own page. A line under the message shows how many replies and who wrote last.',
    'Snooze a conversation: long-press it in Messages and choose Snooze…. It leaves the list until the time you pick, then comes back at the top with a notification.',
    'Export a conversation: a conversation\'s settings, or a space\'s, can save every message as a Markdown file.',
  ]),
  ReleaseNotes('0.12.10', '2026-11-22', [
    'Dress your profile: in Profile › Look, choose an avatar decoration, a border for your picture, a banner, an effect on your name and an effect over your whole profile card. Friends and people in your spaces see them when they open your profile.',
    'Calls: call a friend directly. A friend\'s chat has Voice call and Video call; their phone, Mac and PC ring with Answer and Decline, full screen on a locked Android phone. Missed, declined and unanswered calls are noted in the chat.',
  ]),
  ReleaseNotes('0.12.9', '2026-11-22', [
    'Share your screen in a call: on a Mac, Windows or Linux pick a whole screen or one window; on Android the phone asks. Everyone else sees it large and whole, with Back to call to put it away and View to bring it back.',
  ]),
  ReleaseNotes('0.12.8', '2026-11-22', [
    'Messages with friends by username reach every device on your Uplink account: what you send from your phone shows on your Mac and PC too, and what they send reaches all of them, even a device that was closed.',
    'Emoji shortcodes: type :joy: and it becomes 😂; start typing :jo and matching emoji show over the box, to pick with the arrow keys and Enter, or a tap.',
    'New plugin, Human check: on the networks you choose, someone new is held out of Messages and notifications until they answer a small question your app sends them, which weeds out bots and spam. You can let anyone in or block them from the Held list.',
  ]),
  ReleaseNotes('0.12.7', '2026-11-22', [
    'Messages and circles show how many are unread: a count on the Messages icon, and on each circle in place of its dot (red where you are mentioned).',
    'Notifications: a text the filter hides (a kind you have switched off in Messages, such as political texts or sales, or Spam) no longer notifies, even when the app is closed. It still arrives.',
    'Calls on the Mac: testing your microphone in Settings › Voice and video starts and stops without the spinning wait.',
  ]),
  ReleaseNotes('0.12.6', '2026-11-22', [
    'Calls: the red handle over a call no longer stays on screen after a recording stops, or when the soundboard or voice changer has nothing to show.',
  ]),
  ReleaseNotes('0.12.5', '2026-11-21', [
    'Sign in once, signed in everywhere: a network plugin you sign in to on one device, in the app or with the browser extension, signs in on every device on your Uplink account, the Mac and Windows apps included. Each sign-in page also offers Use the sign-in from your browser.',
    'Plugins you turn on or off reach your other devices within a couple of minutes, even a computer that stays open.',
    'Network plugins on Windows: Messenger, Instagram, Discord, X and Slack now work in the Windows app too.',
  ]),
  ReleaseNotes('0.12.4', '2026-11-21', [
    'Discord, X and Slack plugins in the Marketplace: your Discord direct messages and group chats, your X direct messages and a Slack workspace, read and answered in Messages. They sign in with your browser\'s session; the browser extension does it for every device. None of them allows other apps, so you agree to a warning first.',
    'X\'s messages are end-to-end encrypted: Uplink asks once for your 4-digit X Chat passcode to open them, and doesn\'t keep it.',
    'Browser extension: an account with a verified phone number can sign in. Enter the number, choose Text me a code, then type the code.',
  ]),
  ReleaseNotes('0.12.3', '2026-11-21', [
    'Chat bubbles on Android: a conversation can float on the side of your screen, like Google Messages and Messenger. Turn them on or off in Settings › Notifications.',
    'Plugins sync across your devices: turn one on, or add one from the Marketplace, and your other devices on the same Uplink account follow. Network plugins switch on and offer their sign-in; your sign-ins never leave a device. Settings › Plugins has the switch.',
    'Google Messages in a tap: the browser extension can now sign in to Google for you, in a private window of its own, and Uplink pairs with it from Google Messages\' setup. No copying from the browser\'s developer tools. You still tap Google\'s emoji on your phone.',
    'RCS messages on a computer: one paired with your phone now shows when RCS already comes through the phone, rather than asking you to set it up again.',
    'Test your microphone and speaker in Settings › Voice and video: a live level bar, and Hear yourself through the speaker you chose.',
    'In a call, each face shows when someone is still connecting, reconnecting, on a slow connection, or can\'t connect.',
    'Reply to a message in circle and space chats: press and hold it, then Reply.',
    'Sign up: your 12 recovery words can wait. Choose Later, and a reminder stays in your conversations until you see them.',
  ]),
  ReleaseNotes('0.12.2', '2026-11-21', [
    'Messenger, Instagram and LinkedIn: sign in once, on every device. A new browser extension captures your sign-in for each from a browser you\'re already signed in to and syncs it, sealed, to your Uplink account; your other devices then sign in on their own, so you no longer copy a login onto each one. The relay only ever holds it sealed and cannot read it.',
    'Calls: turning your video off no longer leaves your last frame frozen in your tile on the other side.',
    'Calls: the lines over a call — the recording\'s, a plugin\'s — can be dragged out of the way and folded down to a chip.',
    'Files: a large upload no longer makes the app stutter during a call.',
    'Windows: you can pick files again — a plugin to load, and files and pictures anywhere the app asks for one.',
    'The Archive ring counts only unread archived conversations now, so reading them clears it.',
    'Signal: the code you share to another screen shows properly, or says why it can\'t, instead of a blank bar.',
  ]),
  ReleaseNotes('0.12.1', '2026-11-21', [
    'Record call: open a saved recording in the mixer. In Recordings, tap one and choose Open in the mixer: every voice is a track with its waveform, meter, mute, solo and fader, as during the call. Play it to hear the mix as you set it, tap the tracks to jump around, and Save mix to keep it as a new recording beside the first.',
    'Souls: when you\'re given souls or a badge, you\'re told why ("Bug bounty", say). Straight away if the app is open; if it isn\'t, a card shows what you were given and why the next time you open it.',
  ]),
  ReleaseNotes('0.12.0', '2026-11-21', [
    'Videos from Files spaces can go full screen on your phone too: press the full-screen button and the bars hide and the phone turns to fit the video (upright for a tall one). Back, or the button again, leaves full screen.',
  ]),
  ReleaseNotes('0.11.7', '2026-11-21', [
    'Record call: everyone\'s voice is recorded again, not just yours. Since calls can start through the relay and then reconnect, a person\'s sound could move to a new connection part way, and the recording kept listening to the old one.',
  ]),
  ReleaseNotes('0.11.6', '2026-11-21', [
    'Files spaces: files over 4 GB show in the space again. A big film or backup could finish uploading and still not appear in the list.',
    'Calls: video now shows on both ends. Until now each side saw only their own camera, never the other person\'s. Calls also connect through Uplink\'s relay first, which gets through almost any network, and only try a direct path if the relay can\'t be reached; a call that hasn\'t connected after 15 seconds tries the other way by itself.',
    'Windows: the microphone you pick in a call or in Settings › Voice and video is the one used. Windows used the first microphone it found, whatever you chose.',
    'Windows: calls no longer turn your other sounds down (music, videos, games). If you liked that, switch on Lower other sounds in calls in Settings › Voice and video.',
  ]),
  ReleaseNotes('0.11.5', '2026-11-21', [
    'Files spaces: an upload that stopped part way and can\'t carry on now shows at the top of the space as Unfinished upload, with how much got there and who started it. It held the space\'s room without a word before; now whoever started it or the space\'s owner can remove it to free that room. An upload that does carry on after the app opens again shows how far it had got, and says it is checking the file before going on rather than looking stopped.',
    'Voice changer in calls is instant now: your voice is changed on your own device as you speak, with no delay and nothing sent anywhere. Pick Feminine, Masculine, Deeper, Higher, Child, Older, Monster, Chipmunk, Robot or Radio in the plugin\'s settings: each moves your pitch and the size of your voice separately, so it sounds like a real person of that kind rather than a sped-up recording. ElevenLabs is still there under How calls are changed, for a realistic voice a second or two behind.',
    'Windows: Record call, Live captions and Scribe now work on Windows. Captions and Scribe need Windows\' speech recognition for your language (Settings › Time & language › Speech).',
  ]),
  ReleaseNotes('0.11.4', '2026-11-21', [
    'Calls: when you and someone else can\'t reach each other directly, on a mobile network or a strict workplace, school or hotel network, the call now goes through Uplink\'s relay by itself instead of never connecting. It stays encrypted between you: the relay can\'t hear or see it.',
    'Files spaces: "Getting it ready" is far quicker for a big file, and shows a percentage. Checking a 26 GB file took over twenty minutes; it now takes seconds on a Mac or iPhone and about four minutes on Android and Windows. Checking a download is quicker the same way.',
  ]),
  ReleaseNotes('0.11.3', '2026-11-21', [
    'LinkedIn is no longer a network here: LinkedIn kept signing people out of their own browsers when Uplink used the sign-in. It is gone from the Marketplace and from Settings › Connections, and its saved sign-in and chats are deleted from this device the next time the app starts.',
  ]),
  ReleaseNotes('0.11.2', '2026-11-21', [
    'Networks: one you added (Instagram, LinkedIn and the others) no longer shows as removed after the app starts again while another network is slow to start. Each network now starts on its own.',
  ]),
  ReleaseNotes('0.11.1', '2026-11-20', [
    'Voice changer, live in calls: turn on "Change my voice in calls, live" and everyone in a space\'s call hears you in the voice you chose, a second or two behind as each phrase is changed by ElevenLabs. Your own voice is never heard while it\'s on, nothing is sent while you\'re muted, and a line over the call shows whose voice you have, with a way back to your own.',
    'Record call: the recording no longer floats over the app as a pill. Your red recording line over the call has a Mixer button beside Stop, which opens the tracks, meters and faders full screen.',
  ]),
  ReleaseNotes('0.11.0', '2026-11-20', [
    'Marketplace: WhatsApp, Matrix, Microsoft Teams, Google Chat, Messenger, Instagram and LinkedIn are listed as plugins, on a Networks shelf. Add one and it is switched on in Settings › Connections too, ready to sign in to; remove it and it is signed out.',
  ]),
  ReleaseNotes('0.10.8', '2026-11-20', [
    'Auto leveler: a new plugin that brings everyone in a call to about the same loudness on your device. Quiet voices come up and loud ones come down, a few seconds after each person starts talking, never more than about 9 dB either way. Nothing is sent and nobody else hears a difference. Add it from the Marketplace, or turn it on for a whole circle; press and hold someone in a call to see what it is doing to them.',
    'Soundboard: a new plugin that puts pads in a call. Press one and everyone in the call hears it: an air horn, applause, a sad trombone and nine more. A circle\'s owner and admins can add sounds of the circle\'s own. Add it from the Marketplace, or turn it on for a whole circle in its Settings › Plugins; you choose how loud it is for you, or to hear none of it.',
    'Voice changer: a new plugin that sends your voice messages in another voice, keeping how you said them: your timing, your tone, a laugh or a whisper. It uses your own ElevenLabs account, so each recording goes to ElevenLabs to be changed; if one can\'t be changed it isn\'t sent. In spaces and in chats on other networks, on an Android phone. Add it from the Marketplace, then paste your key and choose a voice in Settings › Voice changer.',
    'Recording a call: the recording\'s pill, with its tracks, meters and mixer, now shows over the call itself (the call\'s page was covering it), and the red line over the call counts the time.',
  ]),
  ReleaseNotes('0.10.7', '2026-11-20', [
    'Connections: Telegram and Signal are Uplink\'s official networks, there and ready to sign in to. The others — WhatsApp, Matrix, Microsoft Teams, Google Chat, Messenger, Instagram and LinkedIn — are now plugins under Connections › Plugins: off until you switch one on, and not run until then. Anything you\'d already connected stays on. Your texts, through Google Messages, are unchanged.',
  ]),
  ReleaseNotes('0.10.6', '2026-11-20', [
    'Spaces and circles: react to messages. Press and hold a message (or right-click on a computer) and pick an emoji; tap a reaction in a circle to add yours or take it off. Everyone can react in read-only spaces.',
    'Circles: a welcome message for new members and a welcome space they land in, read-only spaces where only the owner and admins post, and a system space that shows who joined, was kicked or banned, or became an admin. Set them in a circle\'s Settings › Welcome.',
    'Messenger, Instagram and LinkedIn: your chats on each, among your messages, on a Mac and an Android phone. Connect one in Settings › Connections. None of the three supports other apps, so each asks you to read a warning first; you sign in with the session of a browser signed in to your account.',
    'Faster and smoother everywhere, most of all on Linux: the chat list, long conversations and pictures do far less work, saving chats no longer pauses the screen, changing a setting no longer redraws the whole app, and the call banner no longer keeps the window drawing after a call has ended.',
  ]),
  ReleaseNotes('0.10.5', '2026-11-20', [
    'Game activity: a new plugin that shows friends and the spaces you\'re in which game you\'re playing on your Mac or Windows computer, and for how long. Add it from the Marketplace; it\'s off until you do, and you choose who is told.',
    'Recording a call: every track has a real meter now, with its peaks, its average and a lamp that lights if a voice clips.',
    'Recording a call: a mixer. Press Mixer in the recording to set how loud each voice is in the mix, or mute or solo one, while it records. Each person\'s own track stays as it was recorded.',
    'Recording a call: mark a moment with the flag, and find it again in Recordings.',
    'Signing up is a username and a password. The recovery words\' check can be skipped and done later.',
    'On an Android phone the walkthrough is the texts step, then your username and password.',
    'Circles: owners and admins can kick someone, or ban them so an invite won\'t let them back.',
    'Schedule a message: press and hold Send, or right-click it, to choose when it goes.',
    'Calls: push to talk, and keyboard commands you can set in Settings › Keyboard shortcuts.',
    'On a computer, photos and videos that weren\'t coming through now do, and you can paste a picture into any message field on a Mac.',
  ]),
  ReleaseNotes('0.10.4', '2026-11-20', [
    'Marketplace: plugins have a place of their own now, a storefront on the rail and the dock between Archive and Settings. Settings no longer lists them, and searching Settings for a plugin opens it there.',
    'Plugins from other developers: browse, add and remove reviewed plugins in the Marketplace. Each one says what it can do before you add it, and it only ever sees texts from numbers not in your contacts, on this device.',
    'Make your own: Marketplace › Submit a plugin sends a plugin you\'ve made for review, with its icon, description and tags, and My submissions shows where each one stands.',
    'Developer mode: Settings › Developer › Plugins in development loads a plugin you\'re making from a file, a link or the clipboard, to try it before you submit it.',
    'Report a plugin from its page if something\'s wrong with it.',
    'Profile pictures are sharp: a picture you choose is kept 256 pixels across, not 72. Choose yours again to send friends the sharp one.',
    'Messages: the filter\'s menu stays on the screen on a small phone or in a short window, opening where there\'s room and scrolling its list.',
  ]),
  ReleaseNotes('0.10.3', '2026-11-20', [
    'Messages: Mark all read, Share feedback and the Messages and Codes toggle scroll away with your conversations, so the search stays at the top and the list has more room.',
    'Messages: Clean up is one of those rows now, not a button over the search, so the bar above the search is gone.',
  ]),
  ReleaseNotes('0.10.2', '2026-11-20', [
    'Texts are optional on a phone: Skip this step in the walkthrough, and Uplink works with friends, circles, Telegram and Signal. Turn texts on any time in Settings › Texts.',
    'Circles: a circle\'s picture fills its round in the rail, with only the halo round the open one.',
    'Messages: Mark all read\'s count is a small circle.',
    'Sign up with Discord opens your browser on a computer or an iPhone.',
    'On a Mac or Windows, sign up and sign in are in a small window of their own, as Discord\'s is.',
    'On a Mac or Windows the app keeps your settings and your username across restarts again: since 0.10.0 it forgot them each time it opened, and could send you back to sign up after signing in.',
  ]),
  ReleaseNotes('0.10.1', '2026-11-20', [
    'Circles: give a circle an invite word, so gogho.st/c/bookclub opens it in place of the long link. Set it in its Settings › Invites.',
    'Messages: edit your own messages in spaces and circles, from any of your devices. Edited ones say so.',
    'Profiles: a card like Discord\'s, with a banner in their colour, their badges in a tray and by name, and their status as a bubble.',
    'Badges: choose the one shown beside your name, in your souls. It sits level with the name now.',
    'Messages: Mark all read and Share feedback are a list of rows under the search.',
    'Recording a call: a pill you can move anywhere, opening into each voice\'s track and waveform as it records, like a video editor\'s timeline.',
  ]),
  ReleaseNotes('0.10.0', '2026-11-20', [
    'On a Mac or Windows the app opens on a small splash that checks for updates first, brings one down and restarts into it, then loads the app.',
    'Developer mode: tap Version in Settings › About twelve times to turn it on, on the phone or a computer. Settings › Developer stays hidden until then.',
    'Icons: every icon is Phosphor\'s now, in duotone, in the app and the docs.',
    'Share feedback is in the rail now, just above Settings, on a phone.',
    'Friends: a friend request that didn\'t arrive is sent again until it\'s answered.',
    'Souls: the flame is a soul\'s ghostly white-green now.',
    'Messages: no Circles tab under the rail, which shows your circles; circle invites wait at the top of Messages.',
    'Circles: the rail marks the open circle with a halo in its colour, and something unread with a dot.',
    'Circles: the back arrow sits level with the circle\'s name in its banner.',
    'Circles: less room above the circle\'s name in its banner.',
    'Circles: on a computer, the rail\'s buttons are a little smaller.',
  ]),
  ReleaseNotes('0.9.37', '2026-11-20', [
    'Souls: points with a flame beside Share feedback, a thank-you for reporting bugs. They can\'t be spent yet. Tap them to see yours and your badges.',
    'Badges: some people have a badge or two beside their name, like Bug hunter or Alpha tester.',
    'Circles: a circle\'s picture fills its round in the rail, with no edge of colour round it.',
    'Circles: names in a circle\'s chat take the colour of their highest role, and change as roles are given.',
    'Circles: the back arrow sits in the banner\'s corner, and there\'s a little room before the name\'s arrow.',
  ]),
  ReleaseNotes('0.9.36', '2026-11-20', [
    'Share feedback: report a bug, suggest a feature or tell us anything, with up to three screenshots. Include your username to be in line for bug bounties. On a Mac it\'s in the window\'s top bar, elsewhere beside the search in Messages.',
    'On a Mac the window has its own top bar in the app\'s colours, a little taller, that you drag the window by.',
    'Codes: the tab shows only where codes can come from, your texts or a linked network like Telegram.',
    'Messages: the bar over the search goes when it has nothing in it. Mark all read shows while something is unread, and the cleaner while there\'s something to clean.',
  ]),
  ReleaseNotes('0.9.35', '2026-11-20', [
    'An emoji picker of Uplink\'s own, from the smiley button in any chat: search by name, pick a skin tone, and your recent ones come first. It stays open while you pick a few.',
    'Contacts: Blocked is a button beside Add, not a row of its own.',
  ]),
  ReleaseNotes('0.9.34', '2026-11-19', [
    'Help and docs: step-by-step guides for everything at gogho.st/docs, from Settings › About, and a ? on Pair a computer and Add a Discord server.',
    'Settings › Network is called Routes now, so it isn\'t mixed up with Connections (your linked accounts).',
    'Add a Discord server says what pressing a channel does now: you join it from Uplink, sound and chat both ways.',
  ]),
  ReleaseNotes('0.9.33', '2026-11-19', [
    'Verified numbers: a badge beside the names of people who verified their phone number, in spaces, circles and profiles.',
    'Slow mode: in a circle\'s space settings, let each person write only once in so many seconds. Those who manage spaces don\'t wait.',
    'Recording a call shows as cards in the chat, with icons: who started it, and when it stops, how long it ran, how many voices are in it and where it was saved.',
    'Contacts: tapping a friend you added by username opens your chat with them again.',
  ]),
  ReleaseNotes('0.9.32', '2026-11-19', [
    'Polls in spaces and circles: ask one from the +, with two to ten answers. Tap an answer to vote, tap again to take it back.',
    'A circle\'s back arrow stays inside its banner when you point at it or press it.',
  ]),
  ReleaseNotes('0.9.31', '2026-11-19', [
    'On a computer, Emoji in a space\'s or circle\'s chat opens your computer\'s emoji panel.',
    'A circle\'s name, picture and back arrow sit inside its banner picture, clear of its rounded edges.',
    'Sign up with Discord, Telegram or Signal: your username, name, picture and status are filled in from that account, and it\'s connected to Uplink as you go. Change anything before you continue.',
    'Scrolling down a circle\'s spaces shrinks its banner to just the name and picture as you go, and it grows back at the top.',
  ]),
  ReleaseNotes('0.9.30', '2026-11-19', [
    'Mac download: Uplink for the Mac is a disk image now, signed and checked by Apple. Open it and drag the app to Applications; it opens on any Mac without a warning.',
    'Friends show once each in Contacts and when you choose people to invite, not twice.',
    'A circle\'s banner starts below your phone\'s clock and battery, not behind them.',
    'A profile\'s message box lines up with the choices under it.',
  ]),
  ReleaseNotes('0.9.29', '2026-11-19', [
    'Profile pictures show by people\'s messages in spaces and circles, and in a space\'s members list.',
    'On a computer, Enter sends in a space\'s or circle\'s chat; Shift+Enter starts a new line.',
    'A circle\'s banner sits a little in from the edges, with rounded corners.',
    'Mentions: an @name\'s highlight sits evenly round its letters.',
  ]),
  ReleaseNotes('0.9.28', '2026-11-19', [
    'Windows: the app and its installer are signed under Matt Wisniewski\'s name, so Windows no longer warns about an unknown publisher when you download or install it.',
  ]),
  ReleaseNotes('0.9.27', '2026-11-19', [
    'When someone new joins a circle you\'re in, you\'re told: a notification on your phone, or a note in the app with a way to the circle. Turn it off in Settings › Notifications › Joins in circles.',
    'A circle\'s invite link works for people without the app: its page offers the right download, and once the app is set up it opens the circle for you. With the app already there, Open in Uplink opens it, on a computer too.',
  ]),
  ReleaseNotes('0.9.26', '2026-11-19', [
    'The Messages, Codes and Circles tabs are all there the moment the app opens, without Circles jumping along.',
    'Your phone number is set once, with your profile in Settings › Me › Number: the separate Your number setting is gone.',
    'Record call: Record and Stop are in a space\'s header while you\'re in its call. In a circle, recordings are saved to a folder in one of its Files spaces; choose which in Circle settings › Plugins.',
    'A circle\'s banner is softly blurred and shaded behind its name, so the name reads on any picture.',
  ]),
  ReleaseNotes('0.9.25', '2026-11-19', [
    'Pictures in a space\'s or circle\'s chat, and on Telegram and Signal, open full screen over the chat: pinch or scroll to zoom, tap or press Escape to go back.',
    'SMS spaces list their members, you first: who gets the space\'s messages by text, at which number, and who reads them in the app.',
  ]),
  ReleaseNotes('0.9.24', '2026-11-19', [
    'SMS spaces: members whose phone number is linked get the space\'s messages by text by themselves, and what they text back comes into the space. Text STOP to leave.',
    'Tap someone\'s picture or name in a space, or in a members list, to open their profile. Write to a friend right from it, Send inside the box as everywhere else.',
    'Circles: the owner or an admin can remove someone from a circle. Tap them in the members list: their card has their roles to change, admin, and Remove.',
    'Your profile can show friends your number and linked accounts, if you switch it on in Settings › Me › Profile.',
    'Plugins meant for circles have their own section on the Plugins page.',
    'Circles can have a banner across the top of their sidebar: choose one in Circle settings › Overview.',
  ]),
  ReleaseNotes('0.9.23', '2026-11-19', [
    'What\'s new: after each update, a short list of what changed, like this one. Find it again in Settings › About.',
    'Profiles: set a picture and a status in Settings › Me › Profile. Tap an @ anywhere to see someone\'s card, with what you can do from there.',
    'Live captions: in a call, see what everyone says written out as they talk, translated where you have Translate. Turn them on from the call\'s menu.',
    'Watch together: play a video or song from a Files space for everyone in the call, kept in step on each device.',
  ]),
  ReleaseNotes('0.9.22', '2026-11-19', [
    'Record call: record a space\'s call to one video file with a sound track for each person, named for them. Everyone in the call is asked, and only those who say yes are recorded. Add it in Plugins, or turn it on for a whole circle.',
    'Scribe: a recorded call written out on your device, each line with who said it and when, with a summary where your phone can make one.',
    'SMS spaces: a circle\'s texting space that friends without the app join by text, from one member\'s phone.',
    'Circle plugins: whoever can change a circle can turn a plugin on for everyone in it, in Circle settings › Plugins.',
    'A picture or voice message you send always shows what it is, not just "Delivered".',
  ]),
  ReleaseNotes('0.9.21', '2026-11-19', [
    'Names no longer start with "@". Someone without a display name now goes by their username, the same as everyone else\'s name.',
  ]),
  ReleaseNotes('0.9.20', '2026-11-19', [
    'Mentions: type @ in a space or a circle to mention someone. They get a notification, and messages that mention you stand out.',
    'Unread marks show @ when something unread mentions you.',
    'The Codes tab is always there, even before your first code.',
    'Contacts lists friends by username and by number together, under On Uplink.',
  ]),
];

/// Whether [a] is a later version than [b] ("0.9.10" is later than "0.9.9"); anything unreadable is earliest.
bool laterVersion(String a, String b) {
  List<int> parts(String v) => [for (final p in v.split('+').first.split('.')) int.tryParse(p) ?? -1];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final p = i < x.length ? x[i] : 0, q = i < y.length ? y[i] : 0;
    if (p != q) return p > q;
  }
  return false;
}

/// The entries after [seen] up to and including [current], newest first, [most] at the most.
List<ReleaseNotes> notesSince(String seen, String current, {List<ReleaseNotes> from = changelog, int most = 5}) => [
      for (final r in from)
        if (laterVersion(r.version, seen) && !laterVersion(r.version, current)) r,
    ].take(most).toList();
