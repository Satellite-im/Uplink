# 10. Notes, TL;DR and notifications

The last four chapters were about the conversations themselves. This one is about keeping up with them. When you talk in a dozen places, the hard part isn't writing; it's knowing what needs you, catching up after a day away, and keeping somewhere to put your own thoughts. Uplink has three tools for that. **Notes** is a single page of your own, the same on every device. The **TL;DR dashboard** sums up the last day of everything on one page. **Notifications** tell you when something arrives, with enough in them to act without opening the app. The chapter ends with summaries, widgets and the badge on the app's icon, which are smaller versions of the same idea.

## Notes

### Where Notes came from

People have always used messaging apps to talk to themselves. You send yourself a link to read later, a photo of a parking spot, a list for the shops. Uplink gave this a place early on with **Notes to self**, a conversation with yourself at the top of Messages that was the same on every device. It worked, but a chat is an awkward shape for notes: everything is a separate bubble in time order, you can't fix a line you wrote last week, and a list you keep adding to ends up scattered across forty messages.

So from 0.13.43, Notes is **one note**: a single page of Markdown in a proper editor, the same on every device.

### Opening it

Notes sits where Notes to self did, at the top of Messages. It can also be opened from Contacts, from your own profile card, and from your entry in a person's sheet, all of which used to open the old chat.

The first time you open it, everything from the old Notes to self conversation is folded into the note, so nothing you kept there is lost. The old conversation is still there, read-only, behind **Earlier notes** in the note's header, for anything you want to see as it was, with its pictures and dates.

<figure>
<m-screen title="Notes" back actions="clock">
  <m-p><b>Weekend</b></m-p>
  <m-p>- Pick up the bike from the shop<br/>- Book table at Luca's for Saturday<br/>- Return library books</m-p>
  <m-p><b>Read later</b></m-p>
  <m-p>The long article Sam sent about relays</m-p>
</m-screen>
<figcaption>Notes: one page of Markdown, the same on every device, with Earlier notes behind the header.</figcaption>
</figure>

### Writing in it

The editor is Ghost.md's, built for Markdown. You write plain text, and the marks are drawn as you type:

- `#`, `##` and `###` at the start of a line make headings.
- `-` or `*` starts a bullet list, `1.` a numbered one, and `- [ ]` a checklist you can tick.
- `**bold**`, `*italic*`, `` `code` `` and `[links](https://…)` work as they do in messages.
- `>` starts a quote, and three backticks fence a block of code.

Because it's Markdown, the note is also plain text. Copy it out and it reads fine anywhere; paste Markdown in from elsewhere and it's drawn properly.

There's no Save button. The note is saved a second and a half after you stop typing, and at once when you leave it or Uplink goes into the background.

### The same on every device

Notes is the same on your phone, your computer and anywhere else you're signed in. Edits travel between your devices as changed lines, sealed for your devices alone, through your relay and through the private room your devices share.

That design is what lets two devices be edited apart and still agree afterwards. Suppose your phone is offline on a train and you add a line to your shopping list, while at home your computer adds a line to a different list in the same note. When the phone comes back, both lines are kept. Only when two devices changed the same line does one win, and then it's the newer edit. For a note that one person writes in, that's almost always what you'd want.

> **Note.** A computer that only shows its paired phone's conversations, rather than running its own account, keeps the old Notes to self conversation instead of the new note. A computer signed in to your account in its own right gets the note.

## The TL;DR dashboard

Coming back after a day away is the worst moment in any messaging app. Every conversation has something in it, the unread counts don't say what matters, and the only way to find out is to open each one in turn. The TL;DR dashboard is for that moment: one page that shows the last 24 hours of your circles, your DMs and your other chats, with what you missed first.

### Turning it on

On a computer, or a phone or tablet wide enough to show a pane beside the list, the empty pane says **Choose a conversation** under the Uplink logo. Under that is a switch: **Enable TL;DR Dashboard**. Turn it on and the dashboard takes the pane's place whenever no conversation is open, with the same switch in its header to turn it off.

It's off until you turn it on. A phone held upright has no side pane, so the switch isn't there.

<figure>
<m-screen wide title="Choose a conversation">
  <m-section><m-row icon="layout-grid" hue="indigo" label="Enable TL;DR Dashboard" hint="The last 24 hours of your circles, DMs and chats" switch="off" tap/></m-section>
</m-screen>
<figcaption>The switch under the logo in the empty pane, on a computer.</figcaption>
</figure>

### What it shows

At the top are three tiles: **Circles**, **DMs** and **Chats**. Each counts what you missed and how many messages there were today.

Under them is a card for each place that had something in the last day:

- each text conversation and each friend's DM;
- each conversation from your other networks;
- one card per circle, covering all its spaces;
- spaces of your own.

The cards are in a deliberate order. First come the ones you **missed**: unread and not muted, including unread messages older than a day. Among those, the ones that mention you come first. Missed cards are ringed, with their unread count, and an **@** where you're mentioned. After the missed cards come the rest, newest first.

Pressing a card opens its conversation, its network chat, or its circle at the space with unread messages.

<figure>
<m-screen wide title="TL;DR">
  <m-section title="Missed">
    <m-convo name="Book Club" preview="Riley moved Friday's meeting to 7 and asked you to bring chapter 9 notes." time="@ 3" unread="5" tap/>
    <m-convo name="Maya Chen" preview="Asking whether you still want the concert tickets." time="2:10" unread="2"/>
  </m-section>
  <m-section title="Earlier today">
    <m-convo name="Work Slack · #design" preview="The new icons were approved; launch is next week." time="11:02"/>
  </m-section>
</m-screen>
<figcaption>The dashboard's cards: what you missed first, each summed up on your device.</figcaption>
</figure>

### What a card says

Each card sums up its conversation in a sentence or two, written by your device's own AI model where it has one. That's Gemini Nano on Android, and Apple Intelligence on a Mac or an iPhone, on macOS 26 or iOS 26. It needs **Summaries** to be on, which it is by default, and the model to have finished downloading.

Where there's no model, as on Windows, Linux and in a browser, or while it's still being fetched, each card shows its newest three lines instead. That's less clever but still much faster than opening each conversation.

### What it leaves alone

The dashboard is a reader, not an actor:

- It leaves out archived, blocked and snoozed conversations, conversations held as spam, and chats held by Human check. Each of those is somewhere you put a conversation on purpose to get it out of the way, and the dashboard respects that.
- It marks nothing as read. Looking at the dashboard doesn't change what's unread anywhere.
- It fetches nothing and sends nothing. Everything on it is what your device already has, and the summaries are written on your device.

## Summaries

Summaries are the same on-device sum-ups the dashboard uses, offered in two more places:

- **In the list.** When several messages are waiting in a conversation, its row can show a short summary in italics after a » mark, in place of the newest message.
- **In a conversation.** When a burst of messages has come in, a tap over the composer sums it up. **Close the summary** puts it away.

They're switched in **Settings › Messages › Summaries** (**Summarize unread conversations**). The model they need comes with the operating system. On Android the phone fetches its model over Wi-Fi the first time, and Uplink says so while it waits. Nothing is ever sent anywhere to make a summary.

| Device | Summaries |
|---|---|
| Android | Gemini Nano, on phones that have it |
| Mac | Apple Intelligence, on macOS 26 |
| iPhone | Apple Intelligence, on iOS 26 |
| Windows, Linux, browser | Not available |

## Notifications

A notification has one job: tell you something arrived, and say enough that you can decide whether it needs you now. Uplink's notifications try to give you the whole message and the means to answer it, so that often you don't need to open the app at all.

### On an Android phone

A friend's message arrives as a notification with their **name**, their **picture**, and **every unread message** from them, not only the newest. Under it are three buttons:

- **Reply**, typed straight into the notification. It's sent with Uplink still closed.
- **Mark as read**, which marks it read on all your devices.
- **Mute**, which silences the conversation.

This works with Uplink fully closed. When a message arrives for a closed app, Android starts Uplink briefly without a screen, Uplink opens the sealed message, and posts the full notification. Only if that fails does it fall back to a plain "New message" notification. Before 0.13.36, a closed app could only say "New message".

You won't get a notification for a message you sent yourself from another device, or while a paired computer of yours is open and showing the conversation.

Texts, RCS, network chats and spaces notify too. A few rules decide what makes a sound:

- **Muted conversations** arrive without a notification.
- **Spam** never notifies. Later texts in a conversation that's in Spam arrive silently; **Not spam** turns its notifications back on.
- **Quiet hours** keeps strangers silent at night, and keeps spam, political texts, debt collectors and sales silent always. A quiet text is still shown, on its own notification channel; it just doesn't buzz. That's a plugin, covered in the part on plugins.
- **Spaces** notify only when someone writes **@** and your name. A space's other messages don't notify; you see them as unread instead.

**Settings › Messages › Notifications** holds the rest:

- **Message previews**: whether a notification shows the message's words. Off, it says "New message" and who it's from. Useful if your phone's lock screen is often seen by others.
- **The Copy code button**: texts with a sign-in code get a button on their notification to copy it. Four to eight digits in a text that talks about a code, a PIN, a password or signing in, from a number not in your contacts, count.
- **Mentions** in spaces and circles.
- **Joins in circles**: a notification when someone joins a circle you run.
- **Conversation bubbles**: a conversation's notification gets a bubble button. Press it to keep that conversation floating on the side of the screen, where it opens over whatever you're doing. Drag a bubble to the X to put it away. If Android has bubbles off for Uplink, this row says so and takes you to Android's setting.

A page in **Settings › Messages** lists which of Uplink's notifications still make a sound, with the way to silence each one.

> **Note.** Android stops an app a few minutes after the screen goes off unless it shows a notification. If you've linked networks like Telegram or Signal, whose connections live inside the app, or switched on **Ring when the app is closed** for calls, Uplink keeps running and shows one quiet line at the foot of your notifications to be allowed to. It's as quiet as Android allows, and Android won't let an app hide it. Friends' messages don't need it: those reach a closed app anyway.

<figure>
<m-screen title="Notifications" back>
  <m-section>
    <m-row icon="eye" hue="blue" label="Message previews" hint="Allowed · previews shown" chev/>
    <m-row icon="copy" hue="green" label="Copy code button" switch="on"/>
    <m-row icon="at-sign" hue="purple" label="Mentions" switch="on"/>
    <m-row icon="users" hue="teal" label="Joins in circles" switch="on"/>
    <m-row icon="message-circle" hue="amber" label="Conversation bubbles" switch="off" tap/>
  </m-section>
</m-screen>
<figcaption>Settings › Messages › Notifications on an Android phone.</figcaption>
</figure>

### On a Mac

The Mac shows its own notifications for friends' messages and for texts from your paired phone, with the sender's name and the start of what they wrote. They appear only while Uplink is behind another window. If you're already looking at Uplink there's nothing to tell you. They clear themselves once the message is read anywhere, on the Mac or on another device. A friend's message also plays the message sound.

### On Windows and Linux

Windows and Linux don't show Uplink's notifications yet: a message for a minimised Uplink doesn't pop up. Notifications for networks and mentions on all computers are still to come.

### On an iPhone

The iPhone app isn't out yet. When it is, notifications that wake it while closed are among the things listed as coming soon.

### When the app is locked

If you've set **Lock the app** (the chapter on security covers it), notifications still arrive but hide their words, so someone holding your locked phone learns that a message came and from whom, but not what it says. A friend's call can still be answered or declined from the lock screen.

## The badge on the app's icon

Uplink's icon tells you how much is waiting:

- **On a Mac**, the Dock icon shows the number of unread items across what the navigation shows: messages, circles and the archive.
- **On Android**, each conversation's notification carries its unread count, so launchers that put numbers on icons show the total.

## Widgets on Android

Three home-screen widgets put Uplink on your phone's home screen without opening it. Long-press the home screen, choose Widgets, and find Uplink:

| Widget | Shows |
|---|---|
| **Unread** | How many conversations are waiting, and who from |
| **Conversations** | Your newest conversations; press one to open it |
| **People** | The people you wrote with last, a press away |

<figure>
<m-screen title="Summaries" back>
  <m-section foot="Worked out on this device. Nothing is sent anywhere."><m-row icon="sparkles" hue="purple" label="Summarize unread conversations" switch="on" tap/></m-section>
</m-screen>
<figcaption>Settings › Messages › Summaries, which the dashboard's cards use too.</figcaption>
</figure>

## Putting it together

These tools work best together. A reasonable rhythm for a busy day looks like this:

1. Let notifications handle the urgent things: a friend's message you can answer from the notification, a call, a mention.
2. Mute busy groups and channels you want to read but don't need to be interrupted by. Their unread counts still show, and the dashboard still sums them up.
3. Snooze what you'll deal with later, so it comes back when you said.
4. When you sit down after time away, open the TL;DR dashboard and go through the missed cards first.
5. Put anything you need to remember in Notes, where it's on every device and stays put.

## In short

- Notes is one Markdown note, saved as you type, merged line by line across your devices. The old Notes to self chat is behind Earlier notes.
- The TL;DR dashboard shows the last 24 hours, missed and mentioned first, summed up on your device. It's off until you switch it on in the empty pane, and it marks nothing read.
- Summaries in the list and over the composer use the same on-device models: Android and Apple devices only.
- On Android, friends' notifications show every unread line with Reply, Mark as read and Mute, even with the app closed. Macs notify while Uplink is in the background. Windows, Linux and iPhone notifications are still to come.
- The Mac's Dock badge and Android's launcher count what's unread; Android has three home-screen widgets.
