# 6. Texts and conversations

Uplink began as a texting app, and texts are still at its centre. On an Android phone it can do everything the phone's own messaging app does: send and receive SMS, send and receive picture messages (MMS), keep group texts together, and show delivery reports. On top of that it adds things a plain texting app doesn't have, such as reactions, edits, effects, stickers, voice messages, snoozing and export. It also puts your texts in the same list as everything else you talk on: friends on Uplink, circles, and your other chat networks.

This chapter is about that list and the texts in it. How a single message is written and changed is the next chapter; friends are the one after.

## Where texts come from

A phone's texts belong to one app at a time. Android lets exactly one app be the *default SMS app*: the one that receives texts as they arrive, writes them to the phone's message store, and sends them on your behalf. Every other app can at most read that store. Uplink can work in two ways, and choosing between them is the first decision about texts you make.

### Uplink as your texting app

In the first way Uplink becomes the default SMS app. Android asks you to confirm once, and from then on Uplink sends and receives your texts and picture messages itself. This is the simplest setup: there is one app, it does everything, and nothing else needs to be running.

What you give up is RCS. RCS is the richer form of texting carriers and Google run between Android phones, with typing dots, full-size pictures and group chats over the internet. On Android, RCS runs only inside Google Messages. No other app is allowed to send or receive it. If Uplink is your texting app, people who use RCS can still reach you, but only by ordinary text.

### Beside Google Messages

In the second way, Google Messages stays your texting app and keeps RCS, and Uplink sits beside it. Uplink shows every conversation, texts and RCS alike, in its own list, next to your friends, circles and other networks. When you reply from Uplink, the reply goes out through Google Messages, as RCS where the conversation is RCS.

The setup is a short checklist in **Settings › Messages › Set up RCS**. Uplink ticks each step as it sees it done:

1. Google Messages is installed. It is free from the Play Store, and there is a button to get it if it isn't there.
2. Google Messages is the default SMS app, chosen in Android's **Settings › Apps › Default apps › SMS app**.
3. RCS chats are on in Google Messages. Tap your profile picture there, then **Messages settings › RCS chats**. It can take a few minutes to say Connected.
4. Uplink may read Google Messages' notifications. That is how RCS chats reach Uplink: Uplink reads Google Messages' notifications and nothing else. Every other app's notifications are ignored. If Android refuses to let you switch this on, use **Open Android's page for Uplink**, then the three-dot menu, then **Allow restricted settings**, and try again.
5. Google Messages' notifications stay allowed. Set them to Silent rather than off. Uplink hides each one as it arrives and shows its own in its place; turned off completely, Uplink would see nothing new.

<figure>
<m-screen title="Notification access" back>
  <m-section><m-row icon="ghost" hue="teal" label="Uplink" switch="on" tap/><m-row icon="message-circle" hue="blue" label="Other apps" switch="off"/></m-section>
</m-screen>
<figcaption>Android's own page: Uplink may read notifications, which is how RCS chats from Google Messages reach it.</figcaption>
</figure>

When all the steps are ticked, the page says RCS is set up.

> **Note.** This way depends on what Google Messages shows in its notifications. Google can change that without warning, and if a change breaks something, Uplink can only follow after it.

There is a fuller way to connect as well. Instead of reading notifications, Uplink can be paired with Google Messages the way Google's own web client is, once, with another screen's help. Paired like this, Uplink gets each conversation whole: RCS and texts, pictures, reactions, and when your messages are delivered and read. Google Messages' own notifications are then no longer needed. On a Mac or a Windows PC the same pairing is how a computer gets your full text history: open **Settings › Google Messages** there and scan the code it shows with Google Messages on your phone, under **Device pairing** in its menu. Your phone needs to stay on and online. If you use the Uplink keys browser extension, it can do the Google sign-in part of this for you (see Chapter 9).

### Which to choose

| | Uplink is your texting app | Beside Google Messages |
|---|---|---|
| RCS chats | No: RCS lives only inside Google Messages | Yes, through Google Messages |
| Who sends your texts | Uplink | Google Messages |
| Setup | Say yes once | A checklist of five steps |
| Apps that need to keep running | Uplink | Uplink and Google Messages |

If most of the people you text are on Android and use RCS, staying beside Google Messages keeps their chats rich. If you mostly text iPhones, or you want one app and nothing else, let Uplink be your texting app.

> **Tip.** If you choose Uplink as your texting app but leave RCS switched on in Google Messages, people who use RCS will keep sending you chats there that Uplink never sees. Turn RCS off in Google Messages so they fall back to ordinary texts.

### Texts are off until you want them

The first time you open Uplink it doesn't ask about texts at all. It asks for a username and gets you talking. Texts stay off until you turn them on in Settings, from the Messages section, or by starting the RCS setup. A phone that can't send texts, such as a tablet without a SIM, simply never sees the question.

On a computer, texts come from your phone. Pairing a computer with your phone (see the chapter on computers) brings your texts, picture messages and RCS conversations to the computer's list, and replies typed there go out through the phone. An iPhone has no texts in Uplink at all: outside the EU, Apple doesn't let apps send or read texts.

## The conversation list

Everything you talk on comes together in one list, called Messages: texts and RCS, chats with friends on Uplink, groups of friends, and conversations from your other networks. Circles sit in the rail beside it, each with its own sidebar of spaces. **Home**, the Uplink logo at the top of the navigation, brings you back to this list from anywhere.

### Order

The list's order follows a simple rule. Pinned conversations come first. Then come unread conversations, newest first. Then everything you've read, newest first. A muted conversation keeps its place by date, so it doesn't jump the queue every time it gets a message.

The harder question is what happens when you read something. If the list re-sorted the moment you opened a conversation, the row you just tapped would leap out from under your finger, and so would everything below it. So Uplink holds rows in place while you are using the list:

- A conversation you open by pressing it in the list stays where it is for now.
- It is let go two minutes after you last touched the list. A finger on the screen, a turn of the scroll wheel, or the mouse pointer resting over the list all count as touching it.
- A new message always takes its conversation to the top, held or not.
- A new message in the conversation you have open goes above the chats you have just read, not below them.

The effect is that the list is calm while you work through it, and tidy again when you come back to it.

<figure>
<m-screen title="Messages" actions="check-check,plus">
  <m-convo name="Maya Chen" preview="See you at 7!" time="4:12" unread="2" tap/>
  <m-convo name="Book Club" preview="Riley: chapter 9 is wild" time="3:58" unread="5"/>
  <m-convo name="Dad" preview="Picture" time="Yesterday"/>
  <m-convo name="Sam" preview="Draft: I'll call you after" time="Mon"/>
</m-screen>
<figcaption>Messages: unread conversations first, newest at the top, with Mark all read beside the title.</figcaption>
</figure>

### What a row shows

Each row shows the conversation's picture, its name, the time of its newest message and that message's first line, whichever way it came: an SMS, a picture message, RCS, a friend's message or a network's. A row can show something else on purpose:

- **Draft:** followed by what you typed and didn't send.
- A short summary in italics after a » mark, when several messages are unread and your device can sum them up (see Chapter 10).
- A small network logo beside the picture for conversations from Telegram, Signal and the rest. It sits behind the person's status dot and slides out when you hover over the row.

A status dot on a picture says whether a friend is online, away, busy or invisible. Offline friends show a grey disc. Away and invisible show as grey discs ringed in the page's colour.

### Swipes and the menu

On a phone, swipes do the common things:

- **Swipe left** to archive. Keep swiping past the first stop to delete.
- **Swipe right** to pin to the top.

Each stop has a small vibration, so you can feel where you are without looking.

Press and hold a row, or right-click it on a computer, for its menu: Pin, Mute, Snooze, Archive, Block, Delete and more, and **Select** to choose several rows at once and act on all of them.

### Archive

Archiving takes a conversation out of the list without deleting it. Archived conversations live behind an **Archived** row at the foot of Messages, with a count of how many there are and a red count of any unread among them. Press and hold or right-click that row for **Mark all as read** and **Select all**. A new message from a friend, or through Google Messages, brings an archived conversation back into the list.

### Mute

A muted conversation arrives silently. It still shows in the list, keeps its place by date and still shows its unread count, but it makes no sound and sends no notification. Mute from the row's menu or from the conversation's settings. Many people mute busy group texts they want to read but don't want to be interrupted by.

### Snooze

Snoozing is for a conversation you can't deal with now but don't want to forget. Press and hold it and choose **Snooze…**, then how long:

- For an hour
- For three hours
- This evening
- Until tomorrow, at 9 in the morning
- Until next week, Monday at 9 in the morning

The conversation leaves Messages until then. Its messages still arrive and search still finds it, but it doesn't take up a row. When the time comes it returns to the top with a notification, and it stays at the top until you open it. Press and hold it and choose **Unsnooze** to bring it back early.

<figure>
<m-screen>
  <m-menu title="Snooze Maya Chen">
    <m-item icon="clock">For an hour</m-item>
    <m-item icon="clock">For 3 hours</m-item>
    <m-item icon="clock">This evening</m-item>
    <m-item icon="clock" tap>Until tomorrow (9 AM)</m-item>
    <m-item icon="clock">Until next week (Monday, 9 AM)</m-item>
  </m-menu>
</m-screen>
<figcaption>Snoozing a conversation from its menu: it leaves the list until the time you choose.</figcaption>
</figure>

Snoozes are kept on the device where you set them. The app needs to be running for a snooze to end on time; if the app was closed, the conversation comes back as soon as it opens. Chapter 7 covers snoozing a single message, and spaces can be snoozed too.

### Search and Mark all read

Search at the top of the list finds names, numbers and words across your conversations, snoozed ones included. The round button beside the list's title marks everything read: texts, friends, spaces and every network at once.

### Read on one device, read on all

If you use Uplink on a phone and a computer, a conversation you read on one is read on the other. Each conversation and each space keeps a read mark that only ever moves forward, and your devices pass it between themselves:

- as it moves;
- when a connection comes back after being away;
- after the app was closed;
- to a device catching up.

A paired computer marks things read even while its phone is out of reach, and the phone catches up when they meet again. A conversation that is open on screen counts as read only while Uplink is the app in front. A window left open behind another app doesn't quietly mark everything read.

This works even when your phone and computer are connected to different relays, which can happen now that each device picks the nearest one. Since 0.13.39 your devices share a private room of their own on Uplink's relays, used for copies of what you send, read marks, profile changes and calls. Update every device to that version or newer for it to work.

## Ticks: was it delivered?

Under each message you send is a small mark that says how far it got:

| Mark | Means |
|---|---|
| A clock | Sending. |
| One tick | Sent. |
| Two ticks | Delivered to their phone. |
| Two ticks in colour | Read. For texts, only picture and group messages from phones that report it. |
| A lock | Sealed end to end (see Chapter 8 and the chapter on how messages are sealed). |

Delivery reports and read receipts for texts are set in **Settings › Messages**, under receipts. Delivery reports ask the carrier to confirm each text reached the phone, which some carriers charge for. Read receipts work only where the other phone sends them.

Messages to friends on Uplink use the same marks, and there the colour means the friend's app has shown the message to them.

## A conversation's settings

Tap the cog in a conversation's header, or its name at the top, for its settings:

- **Pin to top**: the same as swiping right in the list.
- **Mute notifications**: the conversation arrives silently.
- **Chat background**: a picture or pattern behind this conversation alone. If the other person uses Uplink too, the background is shared with them, so you both see it. Settings › Appearance has a background for every conversation.
- **Your bubbles here**: a colour for your own bubbles in this conversation, different from your usual colour.
- **Encryption**: sealing your texts with this one person (below).
- **Export conversation**: saving the whole conversation to a file (below).

<figure>
<m-screen title="Maya Chen" back>
  <m-section>
    <m-row icon="pin" hue="amber" label="Pin to top" switch="off"/>
    <m-row icon="volume-x" hue="slate" label="Mute notifications" switch="off"/>
    <m-row icon="image" hue="purple" label="Chat background" chev/>
    <m-row icon="palette" hue="rose" label="Your bubbles here" chev/>
    <m-row icon="lock" hue="green" label="Encryption" chev/>
    <m-row icon="download" hue="blue" label="Export conversation" chev tap/>
  </m-section>
</m-screen>
<figcaption>A conversation's settings, opened from the cog or the name at the top.</figcaption>
</figure>

A group text also has **Group name**, **Add people** and **Leave group**. A conversation with a friend on Uplink has a **Safety number** row as well, covered in Chapter 8.

### Encrypting texts with one person

Texts travel through your carrier as plain words: the carrier, and anyone who can get at its systems, can read them. With someone who also has Uplink, you can seal your texts end to end, so only your two phones can read them, whatever carries them.

1. In the conversation, open its settings, then **Encryption**.
2. Tap **Send my key**. This sends them one text that carries your key.
3. They see your key arrive, with **Turn on** and **Decline**. When they turn it on, your texts are sealed from then on and show a lock.

To find out who else uses Uplink, so it can offer this, Uplink sends an invisible hello to people you text. Switch that off in **Settings › Security › Encrypted texts** if you'd rather it didn't.

To be sure the key is really theirs and not someone in the middle, compare the **safety number**: 30 digits shown on both phones. Hold the phones side by side, or read the numbers to each other on a call. If they match, tap **They match: mark as verified**. If their key ever changes, perhaps because they got a new phone, perhaps for a worse reason, Uplink tells you, and the verified mark goes away until you compare again.

<figure>
<m-screen title="Alex" back>
  <m-banner><b>Alex wants to encrypt your texts.</b></m-banner>
  <m-row-raw><m-btn kind="secondary">Decline</m-btn><m-btn kind="primary" tap>Turn on</m-btn></m-row-raw>
</m-screen>
<figcaption>On the other phone: your key has arrived, and one tap seals your texts from then on.</figcaption>
</figure>

What sealing covers:

| Sealed | Not sealed |
|---|---|
| Your texts with that one person | Group texts |
| | Pictures and voice messages sent as picture messages (MMS) |
| | Who you text and when: your carrier still sees that |

To stop, open **Encryption** again and tap **Turn off encryption**. If their texts start arriving unsealed, say because they removed Uplink, Uplink warns you and offers to turn it off.

> **Note.** Messages between friends on Uplink, in groups of friends and in circles never go as texts. They go over the internet and are always sealed end to end, pictures and all. Encrypted texts are only for people you text by number.

## Export

A conversation's settings have **Export conversation**. It saves every message to a file you keep, in one of two forms:

- **Markdown** (`.md`), which any notes app or text editor opens. It has the conversation's name, a heading for each day, and each message with who sent it and when, with any pictures or files named under it.
- **JSON**, for people who want to process the conversation with a program.

Either can be saved as a zip with the conversation's pictures and files inside, up to 1 GB of them. On a phone you choose where to save it. On a Mac a save panel opens. On Windows and Linux it goes to your Downloads folder.

A space's chat exports the same way, with its threads: **Export chat** in the space's settings, or press and hold the space in Messages.

## Blocking and reporting

Blocking someone stops their messages and calls reaching you. Press and hold their conversation, or open their card, and choose **Block**. For a number, the texts are dropped as they arrive. For a friend on Uplink, their messages and calls are refused. Blocked people are listed in **Settings › Privacy › Blocked**, where you can unblock them.

Reporting goes further: it sends the message you report, and who sent it, to the Uplink team. It's for things that break the terms of use, such as abuse, threats and illegal content. Reports you have made are listed in **Settings › Privacy › Reports you've made**. The chapter on privacy covers what happens to a report.

Plugins handle unwanted texts that don't deserve a block. The Spam filter keeps likely spam out of the way, Kinds of text sorts strangers' texts by what they're about, Unknown numbers says what a number you don't know probably is, and Quiet hours keeps strangers silent at night. All of these are in the part on plugins.

## The look of it all

How your conversations look is up to you. **Settings › Appearance** has the app's looks: Uplink, its own, with a dark Graphite ground in dark mode, and Sharp, crisper and squarer. It also has light and dark, your bubble colour, text size and fonts. Chat backgrounds, emoji style, screen effects and the app's sounds have their own headings there. The chapter on appearance covers all of it. The looks called Dial-Up and Runestone, which some older guides mention, were retired in 0.13.11; a device that had one chosen now opens as Uplink.

## In short

- Uplink is either your texting app, or sits beside Google Messages so RCS keeps working. Choose by how the people you text use RCS.
- The list is pinned first, then unread, then read. Rows you read hold still while you work and settle two minutes later.
- Swipe left to archive or delete, right to pin. Press and hold for everything else.
- What you read on one device is read on all of them.
- Each conversation's settings hold its background, bubble colour, encryption and export.
