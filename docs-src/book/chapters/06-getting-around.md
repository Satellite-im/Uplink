# 5. Finding your way around

Uplink holds a lot: texts, friends, circles, calls, files, other networks, plugins, a wallet, a VPN. An app with that much in it can easily become a maze. Uplink avoids that by laying everything out the same way on every page and every device, and by giving you several quick routes between places. This chapter is a tour of that layout. It is worth reading once even if you find your way around apps easily, because several of Uplink's shortcuts are easy to miss.

## The layout in one sentence

Uplink has a **rail** of places down the left, a **list** beside it, and whatever you open beside that. On a phone, what you open slides over the list instead of sitting beside it.

<figure>
<m-screen rail="messages" circles="Book Club:rose|Night Owls:indigo" wide>
  <m-tabs items="Messages|Codes|Circles" active="Messages"/>
  <m-convo name="Maya Chen" preview="See you at 7!" time="4:12" unread="2"/>
  <m-convo name="Dad" preview="Picture" time="Yesterday"/>
  <m-convo name="Book Club" preview="Sam: Chapter 9 tonight?" time="Mon"/>
</m-screen>
<figcaption>The rail down the left, with Home at the top and your circles under it, beside your conversations.</figcaption>
</figure>

The arrangement is borrowed from Discord and Slack: a column of places on the left, a list of things in the chosen place, and the thing itself. If you have used either, Uplink will feel familiar at once.

## The rail

The rail runs down the left of every page. From top to bottom:

- **Home**, the Uplink logo. It takes you back to your conversations from anywhere, closing Settings, the archive, a circle or an open chat on the way. Whatever you are lost in, Home gets you out.
- **Your circles**, each as its picture. A halo in the circle's own colour marks the one that is open. A dot means something in it is unread; a red number means someone mentioned you.
- **The circled plus** under the circles, which makes a new circle or joins one by its link.
- At the foot: **New**, **Contacts**, **Share feedback**, **your own picture** (which opens your profile and shows the dot people see), and **Settings**.

Rest a pointer on any of them for its name. Right-click one, or press and hold it on a phone, for its menu. A circle's menu has its settings, its members and **Mark as read**. Settings' menu jumps straight to a section.

### New

**New** opens *Start something new*:

| Choice | What it starts |
|---|---|
| **New chat** | A conversation with a person: a friend by username, or a phone number for a text. |
| **New group** | A group of friends, or a group text. |
| **New space** | A space of your own, outside any circle. |
| **New circle** | A circle, with its first spaces. |
| **Join a circle by link** | Paste an invite link someone sent you, or a circle's invite word. |

### Contacts

**Contacts** lists the people you know: your friends on Uplink, your phone's contacts, and the people in your other networks, with search. Press one for their card, from which you can write to them, call them, or add them as a friend.

### A dock instead of a rail

The rail is the default, but **Settings › Developer › Navigation** has three ways round the app:

- **Rail with circles**, the one described here;
- **One dock**, a floating pill along the foot, the same on every page: New, Messages, Contacts, Archive and Settings, with a circle's places in its menu;
- **Changing dock**, the earlier way, where a circle had a dock of its own.

The Developer section is hidden until you tap **Settings › About › Version** twelve times. That is deliberate: these are choices for people who care, and most people never need them.

## The list

Next to the rail is the list. With Home chosen, it is your conversations; with a circle open, it is the circle's spaces.

At the top of your conversations are three tabs:

- **Messages**: texts and chats of every kind;
- **Codes**: sign-in codes from texts, kept out of the way of real conversations;
- **Circles**: your circles as a list, with what is new in each.

Under the search box sit **My files** (your own sealed drive) and, on a phone, **Share feedback**. At the very end of the conversations is the **Archived** row, showing how many conversations are archived, with a red number while any of them are unread. Right-click or press and hold it to mark everything in it read, or open it with everything chosen.

On a computer, the button at the top of the window, or **Cmd+\** on a Mac (**Ctrl+\** on Windows and Linux), hides the list so a chat can have the whole window. The same keys bring it back.

### The empty pane

With nothing open, the pane beside the list shows the Uplink logo and *Choose a conversation*. Under it is a switch: **Enable TL;DR Dashboard**. Turn it on and that pane becomes a summary of the last 24 hours of everything you missed. Part Two explains the dashboard.

## Back and Forward

Uplink remembers where you have been, the way a browser does. It keeps a history of your conversations, the archive, a circle and its space, a section of Settings or Plugins, and the page beside the list. You can step through it:

- with the **arrows in the title bar** on a Mac or a Windows PC, just after the window's own buttons;
- with **Cmd+[** and **Cmd+]** on a Mac, or **Ctrl+[** and **Ctrl+]** elsewhere;
- with the **side buttons** on a mouse.

Back first closes whatever is open over the page, such as a sheet or a picture, before it goes anywhere. Going somewhere new from the middle of your history forgets what was ahead, as in a browser.

## On a phone: swiping

On a phone the gestures do most of the work.

- **Swipe right anywhere** on a page that opened over the list, and it slides away to show the list again. A space goes back to its circle, a circle back to your conversations, and Settings, Plugins and the Archive back to where you were. You do not need to start the swipe at the edge of the screen. Anything inside the page that scrolls sideways itself, such as a wide code block or a row of pictures, keeps its own swipe.
- **Swipe a conversation** left for **Archive**, further for **Delete** (which asks first), or right for **Pin**. The phone gives a little tick as you pass each point, so you know what letting go will do.
- **Press and hold** a conversation, a circle, a space, a person or a message for its menu.

<figure>
<m-screen>
  <m-convo name="Maya Chen" preview="See you at 7!" time="4:12" unread="2" tap/>
  <m-convo name="Book Club" preview="Sam: Chapter 9 tonight?" time="Mon"/>
  <m-menu title="Maya Chen">
    <m-item icon="pin">Pin to top</m-item>
    <m-item icon="clock">Snooze</m-item>
    <m-item icon="archive">Archive</m-item>
    <m-item icon="trash-2" danger>Delete</m-item>
  </m-menu>
</m-screen>
<figcaption>Press and hold a conversation, or right-click it on a computer, for its menu.</figcaption>
</figure>

On an Android phone there are also **home-screen widgets**: **Unread** (how many things are waiting), **Conversations** (your latest chats) and **People** (faces to tap). Add them as you would any widget.

## With a mouse

On a computer, the pointer does a few things that are easy to miss.

- **Right-click** anything with a menu, and a small menu opens right at the pointer, flipping back from the window's edges. Menus opened by a left click, a key or a finger still come up as sheets from the foot.
- **Rest on a message** for half a second, and a small bar appears at its corner: three quick reactions, **Reply**, **Reply in thread** where threads are kept, a pencil to edit your own message, and **…** for the whole menu. A pointer just passing over brings nothing up, and a finger never does. On a message you received the bar sits at the top right; on one you sent, at the top left.
- **Rest on a reaction** for half a second to see who gave it, you first.
- **Select text** in any message box by dragging; double-click for a word, triple-click for the line, Shift-click to stretch the selection.

<figure>
<m-screen title="Maya Chen" back>
  <m-bubble from="them" name="Maya" time="4:10">Are we still on for tonight?</m-bubble>
  <m-row-raw tap><span>❤️ 👍 😂</span></m-row-raw>
  <m-menu><m-item icon="reply">Reply</m-item><m-item icon="message-square-quote">Reply in thread</m-item><m-item icon="ellipsis">More</m-item></m-menu>
  <m-bubble from="me" time="4:12">See you at 7!</m-bubble>
</m-screen>
<figcaption>Resting the pointer on a message brings up its quick reactions, Reply and the rest.</figcaption>
</figure>

## Inside a chat

A few things work the same in every chat, whether it is a text, a friend, a space or a Slack channel.

- **Where you left it.** A chat opens where you last were in it, for as long as the app runs. A down arrow at the foot takes you to the newest message, with a count of what is newer on its corner.
- **Dates on old messages.** A message from before today shows its date beside its time, like *Dec 2 · 3:59 AM*, with the year if it was not this year. Today's messages show only the time.
- **The chat map.** On a computer, a column of short lines runs down the chat's right edge: one line for each message, in the sender's colour. Your own lines come in from the right in your accent colour; others' come from the left. A line is longer where the conversation was quick and shorter where a message stood alone. The lines for what is on screen now are the bright ones. The map swells under the pointer the way the Mac's Dock magnifies its icons. Click a line to jump to that message, or hold the button and drag to scrub through the conversation. Resting on the map shows who was talking in that stretch.
- **Threads** open beside the chat on a wide window, with the chat's own message box; on a phone they open as a page of their own.
- **A circle's members** stand beside its chat when the window is wide enough (1,000 points beyond the rail), and open over the page on a phone or a narrower window, such as an unfolded Galaxy Z Fold. Drag the line between chat and members to make the panel wider or narrower. A double click puts it back.

## The title bar on a computer

On a Mac and on Windows, Uplink draws its own title bar across the top of the window. In the middle it names what is open: the circle you are in, or the conversation you are reading, or just *Uplink*. The Window menu and Mission Control use the same name. Press and drag anywhere empty to move the window, and double-click to zoom it.

From left to right, after the window's buttons and Back and Forward, the right-hand side holds:

| What | What it does |
|---|---|
| **The globe** | The VPN. It is coloured by how the VPN stands, and shows the flag of where you appear while it is on. Press it for the switch, a world map of every place you can leave through, and this month's data. |
| **The shield** | Your privacy and your relay. Green while your address is hidden; ringed in a warning colour when the relay cannot be reached, or when you are on your circles' own relays. Press it and it grows to show the relay you are on, its city and its ping, above switches for **Mask my IP address** and **Route through Tor**, and the relay map. |
| **Stardust** | Your Stardust count, with a gold star that twinkles now and then. Press it for what Stardust is, your badges, and the shop. |
| **Share feedback** | Tell the Uplink team about a bug or an idea. |

<figure>
<m-screen title="Uplink" wide>
  <m-section title="Privacy">
    <m-row icon="shield-check" hue="green" label="Mask my IP address" hint="Calls and links with friends go through the relay" switch="on"/>
    <m-row icon="onion" hue="purple" label="Route through Tor" switch="off"/>
  </m-section>
  <m-section title="Relays">
    <m-row icon="map-pin" hue="blue" label="Frankfurt" hint="In use · 18 ms" value="Ringed"/>
    <m-row icon="map-pin" hue="teal" label="London" hint="24 ms" chev/>
  </m-section>
</m-screen>
<figcaption>Pressing the title bar's shield opens the privacy switches above the relays.</figcaption>
</figure>

On Windows, the window's own minimise, maximise and close buttons sit at the far right, drawn in Uplink's style. Linux keeps its own system title bar (and hides it on tiling Wayland desktops), so these controls live in Settings there instead.

### The dock badge and the mini window

On a Mac, Uplink's Dock icon shows a red count of what is unread across messages, circles and the archive, counting only what the navigation itself shows. On Android, each conversation's notification carries its unread count, so launchers that number their icons show the total too.

During a call on a computer, **Cmd+Shift+O** (**Ctrl+Shift+O** on Windows) pops the call into a small window that floats above everything else, with faces, mute, deafen and leave. Part Four covers calls.

## Settings

Every choice in Uplink lives in **Settings**, gathered under a handful of headings. The search at the top finds any choice by its name, even ones several pages deep (Tor, the PIN, a route) and ones inside plugins. Settings is the one place you never need to memorise.

| Heading | What is in it |
|---|---|
| **Plugins** | First of all: Discover, the plugins you have added, their updates, and making your own. Each plugin's choices are on its page. |
| **Me** | Your profile, number, account and devices, linked accounts, your account key, and **Friends joining**. |
| **Appearance** | The look, light or dark, your bubble colour, text size, the Readable font and custom CSS, and its parts: **Language**, **Chat background**, **Emoji**, **Effects** and **Sounds**. |
| **Keyboard shortcuts** | Every shortcut, push to talk, and moving each to other keys. |
| **Messages** | Your texting app, RCS setup, Enter to send, Faces to emoji, summaries and reactions, with **Receipts** and **Notifications** inside. |
| **Voice and video** | Microphone, speaker and camera, sound quality, noise removal, and lowering other sounds in calls. |
| **Security** | A shield counting the protections that are on, then a switch for each: post-quantum encryption, masking your IP address, Tor, another relay, locking the app, and starting over with new keys. Then Encrypted texts. |
| **VPN** | The VPN's switch, the cities to leave through, this month's data, buying more, and the wallet that signs. |
| **Privacy** | Share usage, Blocked, Reports you have made, and Archived. |
| **This phone** | On Android: Texts, Android's own settings, Ghost Keyboard, and Computers (pairing). |
| **Routes** | How messages travel between Uplink apps, with the relay map. |
| **Host Relay** | Giving your circles disk space and bandwidth from this device. |
| **About** | The version, What's new, the walkthrough again, the docs, and **Updates**. |
| **Developer** and **API** | Hidden until you tap the version twelve times. |

<figure>
<m-screen title="Settings">
  <m-field placeholder="Search settings"/>
  <m-section>
    <m-row icon="puzzle" hue="purple" label="Plugins" chev/>
    <m-row icon="user-round" hue="blue" label="Me" chev/>
    <m-row icon="sun-moon" hue="indigo" label="Appearance" chev/>
    <m-row icon="message-square" hue="blue" label="Messages" chev/>
    <m-row icon="shield-check" hue="purple" label="Security" chev tap/>
    <m-row icon="globe" hue="teal" label="VPN" chev/>
  </m-section>
</m-screen>
<figcaption>Settings, with its search at the top: plugins first, then Me, Appearance and the rest.</figcaption>
</figure>

On a computer, a few rows of its own take the place of the phone's: **Your phone** (pairing), and **Kept on this Mac** (or PC). On a computer paired with a phone, some settings belong to the phone and are changed there.

## Share feedback

Uplink is in its alpha, and the team wants to hear about anything odd. **Share feedback** is always close by: at the right of the title bar on a computer, at the foot of the rail, or under the search in your conversations. After you have sent a few messages, a small strip over the message box says *Help us improve Uplink*, with the same button; its cross puts it away for good.

<figure>
<m-screen title="Share feedback" back>
  <m-tabs items="Bug|Feature idea|Other" active="Bug"/>
  <m-area label="What happened" placeholder="What you did, what you expected, and what happened instead"/>
  <m-upload label="Screenshots" hint="Up to three"/>
  <m-row icon="at-sign" hue="blue" label="Include my username" switch="on"/>
  <m-btn kind="primary" tap>Send</m-btn>
</m-screen>
<figcaption>Share feedback sends a report, with up to three screenshots, to whoever runs your relay.</figcaption>
</figure>

1. Choose what it is: **Bug**, **Feature idea**, **Something confusing**, **Praise** or **Other**, with a few words for a title if you like.
2. For a bug, say what you did, what you expected and what happened instead. For an idea, say what you would like and what it would help with.
3. Add up to three screenshots. A browser cannot attach them yet.
4. Leave **Include my username** on if you want a reply, or credit for a bug bounty.
5. Send. You are told when it has gone, with its number if it has one.

Feedback holds what you write, the screenshots you choose, your username if you include it, and which device and version you use, and nothing else from the app. On Uplink's own relays it goes to the Uplink team. On someone else's relay it goes to that relay's own feedback board where there is one, and the page says which before you send. Real bugs can earn Stardust and the Bug hunter badge.

## Where to go next

You now have the whole of the app's shape: the rail, the list, the pane, the title bar and Settings. Part Two starts using it, with the thing Uplink is mostly for: talking to people.
