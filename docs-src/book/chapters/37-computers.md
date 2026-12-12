# 28. Uplink on a computer

On a computer, Uplink is the same app with more room. The list of conversations and the open chat sit side by side, a circle's members stand beside its chat, threads open at the window's edge, and there is a title bar with a few things in it a phone has no space for. This chapter covers what is particular to computers: installing, using one with or without a phone, pairing, the browser extension, the title bar, the mini window, keyboard shortcuts, the browser version of the app, and how updates work.

## Installing

Uplink comes straight from its own website, not an app store, and keeps itself up to date once installed.

| Computer | Download | Needs |
|---|---|---|
| Mac | uplink-mac.dmg | Apple silicon or Intel, macOS 12 or later |
| Windows | uplink-setup.exe | Windows 10 or 11 |
| Linux (Ubuntu, Debian, Mint, Pop!_OS and family) | uplink-linux.deb | 64-bit PC |
| Any other Linux | uplink-linux-x64.tar.gz | 64-bit PC, GTK 3 and libmpv |

- **On a Mac**, open the disk image and drag Uplink to Applications. It is signed and checked by Apple, so it opens without a warning.
- **On Windows**, run the installer, then open Uplink from the Start menu. The installer is signed.
- **On Linux**, open the .deb with your software centre, or run `sudo apt install ./uplink-linux.deb`. With the .tar.gz, unpack it anywhere and run the program in its folder. It works on Ubuntu 24.04, using whichever version of the libmpv video library is installed.

## With a phone, or without one

<figure>
<m-screen title="Your phone" wide>
  <m-section title="Texts from an Android phone">
    <m-row icon="smartphone" hue="green" label="Link an Android phone" hint="Optional: your texts on this computer too" chev tap/>
  </m-section>
</m-screen>
<figcaption>Settings › Your phone on a computer: linking a phone is an extra, for its texts.</figcaption>
</figure>

A computer is a whole Uplink device on its own. The first time, you choose a username or sign in to your Uplink account with your username and password, or your recovery words, and the app opens. It has everything that isn't a text message: your friends and direct messages, circles, spaces, calls, files, notes, plugins, and your chats from other networks, such as Telegram, Matrix, Slack or Discord. Signed in to the same account as your phone, it has the same friends and the same circles, kept in step over the network. This is how most people use Uplink on a computer, and the only way if your phone is an iPhone.

**Linking an Android phone is an optional extra, for your texts.** The phone does the texting, because it is the one with the SIM card. The computer shows the phone's text conversations in its list beside its own, sends what you type to a number through the phone, and keeps what it has read, sealed, so it opens quickly next time. Linking adds the texts and changes nothing else: the computer stays itself, with its own account, friends and circles. If the phone can't be reached, everything but the texts carries on.

**Use one account on both.** Your chats, friends and circles are the same on the computer and the phone when both are signed in to the same Uplink account, linked or not. Once a phone is linked, **Settings › Your phone** says which account it is on: the same one, none (sign the phone in, in its Settings › Me), or another, with **Use @name on this computer too** to sign the computer in to it.

Computers linked before version 0.13.62 may have taken on their phone's identity; they keep it, as their own account.

What works where:

| | Mac | Windows | Linux |
|---|---|---|---|
| Friends, circles, calls, files | Yes | Yes | Yes |
| Your texts | With a phone linked | With a phone linked | With a phone linked |
| Telegram, Matrix, Slack, Discord and others | Yes | Yes | Yes |
| Signal and WhatsApp | Yes | Not yet | |
| Google Messages (RCS) on the computer | Yes | Yes | |
| Record a call | Yes | Yes | |
| Live captions and Scribe | Yes | Where Windows has speech recognition for your language | |
| Voice messages | Yes | Yes | Yes |
| Title bar with shield and globe | Yes | Yes | No |

## Linking your phone for texts

Linking (pairing) puts your phone's texts on your computer, next to everything the computer already has. Everything between the two is sealed with a key only they share.

1. **On the computer**, open **Settings › Your phone** and choose **Link an Android phone**. Choose how they'll talk, and a QR code appears.
2. **On the phone**, point the camera at the code, or open **Settings › Computers › Pair a computer** and press **Scan the code**. No camera? **Paste the code instead**.
3. **Both screens show six digits.** If they're the same, press **They match** on the phone, then confirm on the computer. If they're not, press **They don't match**: someone may be in between, and pairing stops.

<figure>
<m-screen title="Pair with MacBook Air" back>
  <m-p>Does MacBook Air show the same six digits?</m-p>
  <m-code value="314159"/>
  <m-btn kind="primary" tap>They match</m-btn>
  <m-btn kind="ghost">They don't match</m-btn>
</m-screen>
<figcaption>Pairing ends with six digits on both screens; matching them is what proves nobody is in between.</figcaption>
</figure>

The six digits are the important part. They are worked out on each device from the key the two just agreed. If someone had slipped between the phone and the computer, each would have agreed a different key with them, and the digits wouldn't match. Comparing them with your own eyes is what makes pairing safe.

**Keeping the phone reachable.** Android stops apps it thinks are idle. So that texts keep reaching the computer overnight, let Uplink run in the background: **Settings › Computers › Battery use** explains how and opens the right Android page. While paired, a quiet "Paired with…" notification stays on the phone, because Android requires one for apps that keep running.

**Unpairing.** On the phone, Settings › Computers, press the computer, then **Unpair**. It stops showing your texts and its key is deleted. On the computer, the same is in Settings › Your phone, and **Clear what is kept** removes what it stored. Either way the computer opens again without the texts, and keeps everything else.

On the same Wi-Fi, the computer finds the phone by itself. Elsewhere, or on a network that blocks that, they talk through the relay. Each connection between them is freshly keyed.

## The browser extension

Some chat networks have no official way in for other apps. Uplink signs in to those with your browser's own sign-in, the way their websites do, and the **Uplink keys** extension does that part for you. Sign in to them as you always do in Chrome, and every device signed in to your Uplink account is signed in too, with nothing to copy from one device to the next.

Today that covers Messenger, Instagram, Discord, X, Slack and Google Messages.

### Adding it

The extension isn't in the Chrome Web Store yet, so Chrome adds it from a folder you download. Edge, Brave and other browsers built on Chrome take it the same way.

1. Download **uplink-keys.zip** from the site and unzip it somewhere it will stay, since Chrome loads it from there each time.
2. Go to chrome://extensions and turn on **Developer mode**.
3. Press **Load unpacked** and choose the folder. Pin Uplink keys from the puzzle-piece menu so it's at hand.
4. Click it and sign in with your Uplink username and password. If your account has a verified phone number, choose **Text me a code** and type the code it sends.

### Using it

Sign in to a network in that browser. Discord and Slack need one of their pages opened once after signing in. A few seconds later the extension seals that sign-in and hands it to Uplink's relay. Each of your devices picks it up, switches on that network's plugin, and signs in. When the site refreshes your sign-in, it's sent again by itself. If a synced sign-in fails on a device, that device retries after five minutes, thirty minutes, three hours and twenty hours.

**Google Messages** has its own button, **Set up Google Messages**. After you allow the extension in Incognito, it opens its own private window on Google's sign-in, takes the sign-in once you have signed in, and closes the window. On the device you want it on, Google Messages' setup offers **Use the Google sign-in from your browser**, and Google Messages on your phone asks you to tap an emoji to confirm.

### What it can see

- Only the sign-in cookies of those networks, and the sign-in Discord and Slack send with their own requests. Nothing from other sites, nothing from the pages themselves.
- Discord and Slack tokens are held only in memory while you are signed in; for cookies it keeps a fingerprint rather than the cookie, and it forgets them on Sign out.
- What it sends is sealed with a key made from your recovery words. The relay keeps one sealed copy and can't open it.
- Your password is used the moment you type it and never kept.

> **Note.** These are your own sign-ins to those services, used the way their websites use them. The services don't officially allow other apps, and may sign you out or limit your account.

## Finding your way around on a computer

### The rail and Home

Down the window's left side is the **rail**: at its top, the Uplink logo, which is **Home**. Pressing Home from anywhere closes a circle, Settings, the Archive or an open chat and shows your conversations. Below Home are your circles, as round pictures, and below those the rest of the app. Hover over any of them for its name.

### Back and Forward

Like a browser, Uplink remembers where you've been: conversations, the Archive, a circle and its space, Settings and the Plugins page at a section. **Back** and **Forward** arrows sit in the title bar on a Mac and Windows; **Cmd+[** and **Cmd+]** (Ctrl on Windows and Linux) and a mouse's side buttons do the same. Back first closes whatever is open over the page, such as a picture or a menu.

### The title bar

On a Mac and Windows, the strip across the top of the window is more than a title. On a Mac the window's name is whatever is open: the circle you're in or the conversation you're reading, or just Uplink. Windows gets the same strip, with Uplink's own minimise, maximise and close buttons.

From the window buttons along, the strip holds:

- **Back and Forward**, and a button to **hide the list** beside a conversation (also **Cmd+\**).
- **The VPN globe**, coloured by the VPN's state and showing the flag of where you appear while it's on. Chapter 27 describes its popunder.
- **The shield.** This is the privacy and relay indicator in one. It is green while your address is hidden from the people you talk to. It's ringed in the warning colour when the relay is down, or when the app has fallen back to your circles' relays. Its tooltip says whether your address is masked and which relay is in use. Pressed, it grows to show the relay's dot, city and ping, over a popunder with:
  - **Privacy**: switches for **Mask my IP address** and **Route through Tor** (where the build has Tor).
  - **The relay map**, where pressing a relay moves you to it.
  - **Your relays**, **Relay settings**, and **Show in the title bar**.
- **Your Stardust** count, with its twinkling star, which opens the Stardust sheet.
- **Share feedback**.

<figure>
<m-screen title="Privacy" wide>
  <m-section title="Privacy">
    <m-row icon="eye-off" hue="green" label="Mask my IP address" hint="Calls and links through the relay" switch="on"/>
    <m-row icon="onion" hue="purple" label="Route through Tor" hint="Your relay doesn't learn your address either" switch="off" tap/>
  </m-section>
  <m-section title="Relay">
    <m-row icon="globe" hue="blue" label="Frankfurt" hint="In use" value="18 ms"/>
    <m-row icon="settings" hue="slate" label="Relay settings" chev/>
    <m-row icon="panel-left" hue="slate" label="Show in the title bar" switch="on"/>
  </m-section>
</m-screen>
<figcaption>The shield's popunder in the title bar: the privacy switches over the relay in use and the map.</figcaption>
</figure>

Earlier versions had separate bubbles for the IP mask, Tor and the relay; since 0.13.38 they are one shield.

### Menus and the mouse

A right-click opens a small menu at the pointer, flipping back from the window's edges. Menus opened another way, by a left click, a key or a finger, are sheets from the bottom as on a phone. Resting the mouse on a message for half a second brings up a small action bar: three quick reactions, Reply, Reply in thread, Edit on your own messages, and "…" for the full menu. Text in every message box can be selected with the mouse: drag to select, double-click for a word, triple-click for the line, shift-click to extend.

Drag files onto a Files space or a conversation to send them. Paste a picture to attach it.

## Calls on a computer

Calls are covered in full earlier in the book, but a few things are particular to computers.

**The mini window.** **Cmd+Shift+O**, or the button in the call's dock, shrinks the call into a small window that floats above every other window, with faces, **Mute**, **Deafen** and **Leave**. Press it again to go back. It's for keeping a call in view while you work in other apps.

<figure>
<m-screen title="On your phone" back>
  <m-p>The call in Book club › Lounge is on your Pixel.</m-p>
  <m-btn kind="primary" icon="mic-off" tap>Mute</m-btn>
  <m-section>
    <m-row icon="headphone-off" hue="slate" label="Deafen" switch="off"/>
    <m-row icon="volume-2" hue="blue" label="Volume there" value="80%"/>
    <m-row icon="laptop" hue="green" label="Switch to this device" chev/>
    <m-row icon="phone-off" hue="red" label="Leave" danger/>
  </m-section>
</m-screen>
<figcaption>The remote control for a call running on another of your devices, with Switch to this device.</figcaption>
</figure>

**Controlling a call from another device.** If you're in a call on your phone and sitting at your computer, the computer shows a pill over every page saying which device the call is on, with a microphone toggle. Pressed, it opens a remote control with a large mute button, Deafen, the call's volume on that device, Leave, and **Switch to this device**, which moves the call to the computer. The same works the other way round.

**Sound on a Mac.** On a Mac, if you're using a Bluetooth headset that dropped into its low-quality call mode, a line under the call's status says so and offers one press to use the Mac's own microphone instead, which keeps the headset in its good mode. A headset's muted microphone is released after a few seconds so the headset can switch back.

**Lower other sounds in calls.** Off unless you choose it, under Settings › Voice and video. On a Mac, leaving it off means Apple's voice processing isn't used, so other apps aren't turned down during calls. On Windows, Windows itself turns other apps down during calls according to its own Communications setting; a row there, **Open Windows' sound settings**, points you to "Do nothing".

## Voice messages

Click the microphone beside the message box, in any kind of chat. The box becomes a recorder: a red dot, the time it has run, a meter of how loud you are, and the most it can run. **Send** sends it, the bin throws it away; **Enter** and **Esc** do the same. The first time, the computer asks to let Uplink use the microphone. A text's voice message is sent by the phone and can be as long as the carrier allows; anywhere else, up to five minutes. They are the same kind of clip a phone records, so phones play them and the computer plays theirs. Linux records voice messages too.

## Keyboard shortcuts

On a computer, and on a phone or tablet with a keyboard, the app can be driven from the keys. Below, Cmd is Ctrl on Windows, Linux and a phone, and Option is Alt.

| Shortcut | What it does |
|---|---|
| Cmd+K | Jump to a conversation, or to a place in the app, by typing its name |
| Option+Down / Option+Up | Next or previous conversation in the list |
| Cmd+F | Search the conversations |
| Cmd+N | Start something new: a chat, a group, a space or a circle |
| Cmd+Shift+R | Mark everything in the tab shown as read |
| Cmd+\ | Show or hide the list beside a conversation |
| Cmd+W | Close the conversation or page beside the list |
| Cmd+[ / Cmd+] | Back / Forward |
| Cmd+1, 2, 3, 4 | Messages, Contacts, Archive, Spaces |
| Cmd+5 | Plugins, in Settings |
| Cmd+, | Settings |
| Cmd+/ | The list of shortcuts |
| Cmd+B / Cmd+I / Cmd+E | Bold / italic / code |
| Cmd+Shift+X | Strikethrough |
| Cmd+Shift+P | Spoiler, hidden until pressed |
| Cmd+Shift+B | Quote the line |
| Cmd+Shift+M | Mute or unmute in a call |
| Cmd+Shift+D | Deafen or undeafen |
| Cmd+Shift+E | Leave the call |
| Cmd+Shift+O | The mini window |
| ` (backtick) | Push to talk, held, while push to talk is on |

Up in an empty message box loads your last message for editing. Enter sends and Shift+Enter starts a new line (or the other way round, if you change it in Settings › Messages). Esc closes a picture or menu.

<figure>
<m-screen title="Keyboard shortcuts" back>
  <m-section title="Go to">
    <m-row label="Back" hint="To where you were before" value="Cmd+["/>
    <m-row label="Forward" hint="To where you came back from" value="Cmd+]"/>
  </m-section>
  <m-section title="Calls">
    <m-row label="Mini window" hint="The call in a small window above every other, and back" value="Cmd+Shift+O" tap/>
    <m-row label="Push to talk" hint="Hold to talk in a call while push to talk is on" value="`"/>
  </m-section>
</m-screen>
<figcaption>Settings › Keyboard shortcuts; press any shortcut to give it other keys.</figcaption>
</figure>

Every shortcut can be moved in **Settings › Keyboard shortcuts**: press a shortcut, **Change the keys**, press the keys together, and **Save**. If another shortcut already has those keys, it says so; saving moves them over and leaves the other on no key. **Use no key** turns one off, **Put back** returns it, and **Put every shortcut back** resets them all. Copy, paste, cut, select all, undo, redo and quit can't be taken. A shortcut on a single key, like push to talk, waits while you're typing so the key still types. Shortcuts are kept per device.

## Notifications on a computer

On a Mac, a message from a friend, or a text through your paired phone, shows a native notification with who wrote and what, but only while Uplink is behind another window: if you're looking at the app, a notification would be noise. Notifications clear themselves once the message is read on any of your devices. The Dock icon shows the number of unread items, counted the same way the app's own navigation counts them, and a friend's message plays the message sound.

Windows and Linux don't yet show notifications for messages, and networks and mentions don't notify on computers yet.

## Opening links privately

Some networks, Google Messages in particular, need a browser sign-in to set up. Where that happens on a computer, Uplink opens the page in a private window of a browser you have, trying Firefox, Chrome, Edge, Brave and Vivaldi in turn, so the sign-in doesn't mix with your everyday browsing. Safari can't be opened privately from another app, so on a Mac with only Safari it tells you instead.

## Uplink in a browser

Uplink also runs in a web browser, at satellite.im/app, with nothing to install. It has friends and direct messages, circles, spaces, calls and Files spaces. It is useful on a borrowed computer or a work machine where you can't install apps.

A browser is a more limited place, so a few things differ:

- **Signing up asks for a password**, because a browser keeps no recovery words. Everywhere else, sign-up asks only for a username.
- **No Uplink wallet**, since its key is never made in a browser; a connected WalletConnect wallet works.
- **No Tor, no Direct, no local network, no VPN, no hosted relay**: each needs the app's native core.
- **No Plugins page** for installing plugins.

## Updates

Uplink updates itself.

- **Where automatic updates are on and the copy can install itself**, the update downloads quietly. When it's ready, "Uplink X is ready" appears with **Relaunch now**. On a computer's wide window this shows as a tab over the open chat's message box, with the version and its progress and a cross that dismisses it for that version. An update interrupted by a restart is fetched again when the app starts.
- **Where it can't install itself**, it says the update "is out" with **Update now**.
- Computers check **every hour**.
- On Windows and Linux an update is taken only if it is signed with Uplink's release key. An unsigned one is never downloaded.

Settings › About holds **Automatic updates** and **Check for updates**.

### On Linux

How a Linux update finishes depends on how you installed it:

- **The .tar.gz**: the new version is unpacked beside the old. **Restart to update** in Settings swaps it in, or it happens the next time you open the app. The folder you unpacked into must be yours, such as one in your home folder.
- **The .deb**: installing a package needs your password, so the app can't do it alone. It downloads and checks the new package, then shows the one command that installs it, with **Copy the install command**. Paste it into a terminal, then open Uplink again.

On tiling Wayland desktops, Uplink hides its own header bar, since the desktop manages windows itself.

### When an update is required

<figure>
<m-screen title="Update Uplink to keep going">
  <m-p>This version is too old to keep working with Uplink's relays. Update now, and nothing is lost.</m-p>
  <m-btn kind="primary" icon="download" tap>Update now</m-btn>
  <m-btn kind="secondary" icon="refresh-cw">Try again</m-btn>
  <m-btn kind="ghost" icon="external-link">Download from satellite.im</m-btn>
</m-screen>
<figcaption>The rare full-screen page that covers a version too old to keep up, rather than letting messages go missing.</figcaption>
</figure>

Very occasionally, a version of the app becomes too old to keep working with Uplink's relays, usually because something about how messages are sealed changed. Rather than quietly losing messages, the app then covers itself with a full-screen page, **Update Uplink to keep going**, with **Update now**, **Relaunch now**, **Try again**, and **Download from satellite.im**. Computers restart into the update by themselves unless it needs a password. This applies on Android, Mac, Windows and Linux.

### What's new

The first time the app opens after an update, **What's new** lists what the update brought, a line for each thing, in plain words. If you missed it, it's in **Settings › About › What's new**, along with every earlier release's lines.

## In short

- Uplink runs on Mac, Windows and Linux as a device of its own. Linking an Android phone is optional and adds its texts; one account on both keeps the rest the same. Pairing is safe because you compare six digits.
- The Uplink keys browser extension signs your devices in to Messenger, Instagram, Discord, X, Slack and Google Messages from your browser.
- On a Mac and Windows the title bar holds Back and Forward, the VPN globe, the privacy shield with the relay map, Stardust and Share feedback.
- The mini window keeps a call above your other windows, and a call on one device can be controlled from another.
- Every shortcut can be moved. Updates install themselves and are signed. A too-old version says so and updates before going on.
- The browser version at satellite.im/app has most of the app, without the things that need the native core.
