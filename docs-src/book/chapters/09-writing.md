# 7. Writing a message

A message is the smallest thing in Uplink and the one you'll make most. This chapter follows a message from the moment you start typing it to the moments after it's sent, when someone reacts to it, replies to it, or starts a thread under it. Almost everything here works the same in a text conversation, a chat with a friend, a group of friends and a circle's space. Where a place differs, the chapter says so.

## The composer

The box you type into is called the composer. Uplink has one composer, and it's used everywhere you can write: a conversation, a space's chat, a thread, a network's chat. Whatever you can do in one of them, you can do in a thread of it too. That was a deliberate choice: a thread or any new place to write never gets a cut-down box with fewer buttons.

The composer keeps its height while you type. Its buttons stay on the same line as your text, Send fades in once there is something to send, and the box grows only as your words wrap onto more lines. Around the box are:

- **+**, which opens what can go in a message here: photos and files, a poll in a space, and in a chat with a friend, Send coins, Share my wallet address and Send Stardust.
- **Stickers, GIFs and emoji**, in one picker.
- **The microphone** for a voice message, in the place where Send will be once you've typed something.

On a computer, **Enter** sends and **Shift+Enter** starts a new line. On a phone the keyboard's return key adds a line, unless you turn on **Enter to send** in **Settings › Messages**.

<figure>
<m-screen title="Maya Chen" back actions="settings">
  <m-bubble from="them" time="4:10">Dinner at Luca's?</m-bubble>
  <m-bubble from="me" time="4:12">Yes! 7?</m-bubble>
  <m-row-raw><span class="m-iconbtn"><svg class="i"><use href="/docs/icons.svg#plus"/></svg></span><m-field placeholder="Message"/><span class="m-iconbtn"><svg class="i"><use href="/docs/icons.svg#mic"/></svg></span></m-row-raw>
</m-screen>
<figcaption>The composer: + on the left, the microphone where Send will be once you type.</figcaption>
</figure>

The composer works with a mouse as well as you'd expect from a text editor on a computer: drag to select, double-click for a word, triple-click for a line, and Shift-click to extend a selection. That holds in every message box in the app.

## Formatting

Uplink formats a message from plain marks you type around words, the way many chat apps do. The marks go out exactly as you typed them, so someone reading on a phone's ordinary texting app, on Telegram, or on an older Uplink sees the asterisks and can still read the message. Uplink draws them formatted:

| You write | You get |
|---|---|
| `**bold**` or `__bold__` | **bold** |
| `*italic*` or `_italic_` | *italic* |
| `~~strike~~` | struck through |
| `` `code` `` | `code` in a fixed-width font |
| three backticks on the lines before and after | a block of code |
| `>` at the start of a line | a quote |
| `\|\|spoiler\|\|` | hidden until tapped |
| `[words](https://…)` | a link under those words |
| `- ` or `1. ` at the start of lines | a list |

Links and @mentions still work inside formatting, and nothing inside code is formatted. Each kind of mark stays on one line, except code blocks. To type a mark itself without formatting, put a backslash before it: `\*`.

While you type to a friend or in a space, the marks are dimmed in the box, so you can see where formatting starts and stops. In a chat with a friend, selecting words offers **Bold**, **Italic** and **Code**. On a computer, the usual shortcuts work: bold, italic, strikethrough, spoiler and quote each have a key, listed in **Settings › Keyboard shortcuts**. Notifications show your words without the marks, and a spoiler as a solid block, so nothing is given away on a lock screen.

## Emoji, faces and shortcodes

There are three ways to put an emoji in a message.

**The picker.** The emoji button opens a searchable picker. Your most recent emoji come first. You can set a skin tone once and it's used from then on.

**Shortcodes.** Type a colon and a name, such as `:joy:` or `:thumbsup:`, and the emoji goes in its place. Suggestions appear as you type after the colon, so `:pa` already offers party popper and palm tree.

**Faces to emoji.** Type a face in letters, such as `:D`, `:P`, `<3` or `;)`, and it becomes the matching emoji when you type the space after it, or when you send if it ends the message. Uplink is careful about where it does this: never inside a link, a time like 10:30, a word, `code` or anything you pasted. It's on by default; turn it off in **Settings › Messages › Writing › Faces to emoji** if you like your faces in letters.

<figure>
<m-screen title="Messages" back>
  <m-section title="Writing" foot="Faces typed in letters become emoji as you type the space after them.">
    <m-row icon="smile" hue="amber" label="Faces to emoji" switch="on" tap/>
    <m-row icon="send" hue="blue" label="Enter to send" switch="off"/>
  </m-section>
</m-screen>
<figcaption>Settings › Messages › Writing, where Faces to emoji can be turned off.</figcaption>
</figure>

A message of one to three emoji and nothing else is drawn large, about four or five times the size of text, with no bubble around it.

How emoji look is up to you, in **Settings › Appearance › Emoji**: your phone's own, Noto, Twemoji, OpenMoji, or Outline. The choice changes only how they look on your device; what you send is the same emoji either way.

## Stickers and GIFs

Stickers are Uplink's own: five packs called ghost, love, mischief, party and sweet. A sticker sends as a picture, so anyone can see it, and in a chat with a friend it's drawn without a bubble.

GIFs come from a search in the same picker. The search goes through your relay, so the GIF service sees the relay's address rather than yours.

> **Note.** In a text conversation, a sticker or GIF is a picture message (MMS), which travels over mobile data even when your phone is on Wi-Fi, and may count against your plan.

## Effects

Effects are short animations that play over the whole conversation, or change how a single bubble arrives. There are two kinds.

**Screen effects** fill the screen: confetti, balloons, hearts, fireworks, lasers, spotlight, echo, celebration, snow, kisses, and more, about twenty in all. Uplink plays the iPhone's effects, the ones Google Messages plays on certain phrases, and one of its own, ghosts.

**Bubble effects** change how one message arrives: **slam**, **loud**, **gentle** and **invisible ink**. Invisible ink hides the words until they're touched or hovered over.

An effect can be set off in three ways:

1. On purpose: press and hold a message, choose **Effects**, and pick one. It plays for anyone reading in Uplink.
2. By words: certain phrases set off their effect by themselves. "Happy birthday" brings balloons, "Congratulations" brings confetti, and so on.
3. By a key emoji: a message of nothing but certain emoji, a single balloon for instance, plays its effect.

Reacting with certain emoji plays an effect too, for both of you. Turn effects off, or choose which play, in **Settings › Appearance › Effects**. If your device is set to reduce motion, effects stay still.

When someone on an iPhone sends a text with an effect, their phone adds "(sent with Lasers)" for phones that can't play it. Uplink reads that note and plays the effect instead of showing the words.

## Voice messages

Press and hold the microphone and talk; let go to send. Slide away to cancel. A voice message is a recording, shown as a wave with its length. The person you send it to presses play.

The **Voice changer** plugin can send your voice messages in another voice, keeping how you said them: your timing, emphasis and feeling. It works through ElevenLabs with your own key, and is covered in the part on plugins.

Voice messages work on every platform, Linux included.

## Pictures and files

**+ › Photos** sends pictures, up to five in one message, and **+ › Files** sends any file. You can also paste a picture into the composer on a Mac or Windows PC, from a browser, a screenshot tool or an office app, or drag files onto the conversation.

In a chat with a friend, pictures are shown large. Press one to see it full screen, where **Copy** and **Save** are at hand. Pictures from an iPhone in HEIC format are shown on Android, iPhone and Mac.

Between friends and in circles, pictures and files go over Uplink sealed end to end, at their full size. In a text conversation they go as a picture message, which carriers shrink.

## Replying

Swipe a message to the right on a phone, or use **Reply** in its menu or hover bar, and your next message is a reply to it. The message you replied to is quoted above yours, with who wrote it. Pressing the quote takes you to the original. Replies with quotes work in texts, chats with friends, spaces and most networks.

## Reactions

A reaction is a quick answer without words: an emoji hung on someone's message. Press and hold a message for the six quick reactions, or open the full picker for any emoji.

How reactions look depends on where you are:

- **In a one-to-one chat**, they sit on the bubble's edge as small stickers.
- **Everywhere else**, in spaces, groups and network channels, they're pills under the message, each with its emoji and a count. Press a pill to add or take back your own reaction; the **+** at the end opens the full set.

On a computer, rest the pointer on a reaction for half a second and a small popup lists who gave it, with yourself first as "You". This works in spaces and texts, where who reacted is known.

In a text conversation, a reaction goes as a short text that every phone understands, such as *Reacted with a heart to "See you at 7"*. Google's and Samsung's apps show it as a reaction; Uplink does too.

<figure>
<m-screen>
  <m-row-raw><span style="font-size:1.5rem">❤️ 👍 👎 😂 ‼️ ❓</span></m-row-raw>
  <m-menu><m-item icon="reply">Reply</m-item><m-item icon="pencil" tap>Edit</m-item><m-item icon="copy">Copy text</m-item><m-item icon="sparkles">Effects</m-item><m-item icon="clock">Snooze</m-item><m-item icon="trash-2" danger>Delete message</m-item></m-menu>
</m-screen>
<figcaption>Press and hold a message, or right-click it, for the quick reactions and its menu.</figcaption>
</figure>

## The hover bar

On a computer, rest the mouse on a message for half a second and a small bar appears at its top corner: the top right of a message you received, the top left of one you sent. It holds:

- three quick reactions;
- **Reply**;
- **Reply in thread**, where threads exist;
- a pencil to **Edit**, on your own messages;
- **…** for the full menu.

The half-second wait is so that moving the mouse across a conversation doesn't flash bars at you. The bar never appears for touch. Where there's no room above a message, it tucks back over the bubble, and in right-to-left languages it's mirrored.

Right-clicking a message opens its full menu as a small menu at the pointer. Menus opened by a click, a key or a finger come up as a sheet from the bottom instead.

## Editing

Everyone sends a message with a mistake in it sooner or later. How you fix it depends on where it went.

**To a friend, in a group or in a space**, an edit changes the message for everyone. Use the pencil on the hover bar, **Edit** in the message's menu, or the fastest way: press **Up** in an empty composer. That loads your newest message for editing, even if someone else wrote after you. In a space it's your newest message there; in a thread, your last reply in it. If the composer has text in it, Up moves through your text as usual. An edited message is marked as edited.

**In a text conversation**, a text can't change once it's on the other phone. So **Edit** offers two things:

- **Change on this phone only**, which corrects your own copy;
- **Send correction**, which sends the new words as a follow-up.

**Deleting** works the same way. Between friends and in spaces it removes the message for everyone. In texts it removes it from your phone.

## Threads

A thread is a side conversation hanging off one message. Threads keep a chat readable: a long back-and-forth about one point can happen without burying everything else.

Start one with **Reply in thread** from a message's hover bar or menu. Under the message, a card appears, at most a column wide, with an accent bar down its side. Its first line shows the thread mark, how many replies there are, and when the last one came. Its second line shows the face and name of whoever replied last and the start of what they wrote.

Press the card to open the thread:

- **On a computer**, it opens in the aside at the window's end, beside the chat, the same place a circle's members list goes. You can keep reading the chat while the thread is open.
- **On a phone**, it opens as a page of its own.

The thread opens at its newest reply and follows new ones as they come in. A short thread shows from its top. Replies are drawn just as the chat draws them, and you can edit and delete your own. A thread's composer is the full composer: files, stickers and voice messages all go into a thread too.

In a circle, threads are also listed in the sidebar under their space, joined to it by a line, newest first. Each is named by the start of the message it hangs from, with its reply count. Pressing one opens the space with the thread beside it.

Marking a space read, or opening it, covers its threads' replies too.

Threads from other networks are kept as threads. Slack, Google Chat and Matrix threads stay off the main chat under an "N replies" card, and **Reply in thread** sends into the network's own thread, so people there see your reply where it belongs.

<figure>
<m-screen title="Thread" back>
  <m-bubble from="them" name="Riley" time="3:40">Who's bringing the projector on Friday?</m-bubble>
  <m-bubble from="them" name="Sam" time="3:42">I can, if someone has the cable.</m-bubble>
  <m-bubble from="me" time="3:45">I've got the cable.</m-bubble>
  <m-field placeholder="Reply in thread"/>
</m-screen>
<figcaption>A thread on a phone, as its own page: the message it hangs from at the top, replies under it.</figcaption>
</figure>

## Dates and times

Each message shows its time. A message from before today shows its date as well, such as "Dec 2 · 3:59 AM". The year is added when it's not this year. Today's messages show the time alone.

## Typing

While a friend is writing to you, or someone is writing in a space you have open, a line above the composer says so and names them. Typing is never stored anywhere. To a friend or a group member, it's sent only while they're online. In a space, it rides the space's passing signal. Your device sends it every three seconds while there's text in your box, and it's forgotten six seconds after the last one.

Typing is shown only in Uplink's own chats: friends, groups of friends, spaces and their threads. It isn't shown for texts or other networks, and there's no setting to turn it off.

## Scheduling a message

Sometimes the right moment to send something isn't now: a reminder for tomorrow morning, or a reply you'd rather not send at midnight. Write the message, then press and hold Send, or right-click it on a computer, and choose **Schedule message**. You're offered:

- In an hour
- This evening, at 6
- Tomorrow, at 9 in the morning
- Monday, at 9 in the morning, offered from Friday
- **Pick a time**: any time in the next eight days, in steps of five minutes

The message waits in a strip over the composer, with the time it will go. The strip has **Send now**, **Change the time** and **Cancel**.

Scheduling works for words only, not pictures or files. It works everywhere you can write: texts, friends, groups, network chats and spaces. The app sends the message itself while it's running. If the time passes while Uplink is closed, the message goes as soon as it opens.

<figure>
<m-screen>
  <m-menu title="Schedule message">
    <m-item icon="clock">In an hour</m-item>
    <m-item icon="clock">This evening (6 PM)</m-item>
    <m-item icon="clock" tap>Tomorrow (9 AM)</m-item>
    <m-item icon="calendar-clock">Pick a time</m-item>
  </m-menu>
</m-screen>
<figcaption>Press and hold Send, or right-click it, to send a message later.</figcaption>
</figure>

## Snoozing a message

The previous chapter covered snoozing a whole conversation. You can also snooze a single message, for something you need to come back to and don't want to lose in the scroll. Press and hold it and choose **Snooze**, then when. At that time it comes back as a notification, and as a reminder pinned at the top of its conversation that shows the message; the conversation itself comes to the top of Messages. **Show the snoozed message** in the reminder takes you to it. Snoozed messages are kept on the device where you snoozed them.

A space can be snoozed as well, from its menu, the same way a conversation is.

## Smart replies and reminders

Where your device has a small AI model of its own, Uplink uses it to save you some typing. Everything runs on the device; nothing is sent anywhere to do this.

- **Smart replies.** When a message is waiting for an answer, three short replies appear over the composer. They're worked out from the conversation, so "Are you still coming tonight?" might offer "Yes, see you there", "Running late" and "Can't make it". Tap one to send it.
- **Remind me.** A message's menu has **Remind me**: pick when, and you're reminded to follow up. After you send something that promises a thing, such as "I'll send it tomorrow", Uplink offers a reminder by itself.

Which model does the work depends on the device:

| Device | Model |
|---|---|
| Android | Google's ML Kit Smart Reply, and Gemini Nano where the phone has it |
| Mac and iPhone | Apple Intelligence, on macOS 26 and iOS 26 |
| Windows, Linux, browser | none: these suggestions don't appear |

The **Replies** plugin, on from the start, is what offers these; its choices are on its page in **Settings › Plugins**. The same models write the summaries described in Chapter 10.

## Links

A link in a message becomes a card with the page's picture and title. To make a card, your relay fetches the page, not your device, so the site sees the relay's address and not yours. Previews are on for every site by default. The **Link previews** plugin has the choices.

Some things in messages become buttons by themselves: a date offers to go in your calendar, an address to open in maps, a tracking number to track, a phone number to call. That's the **Quick actions** plugin.

## The chat map

On a computer, down the right-hand side of a conversation runs a thin gutter called the chat map. It has one short line per message, coloured by who sent it, and longer where the talk was fast. It's a picture of the whole conversation at a glance.

- Hover over it and it magnifies around the pointer, like the Dock on a Mac.
- Press anywhere on it to jump there.
- Hold and drag to scrub through the conversation.
- Hovering or tapping shows the stretches of conversation with the faces of who was talking and a line about each.

When you come back to a conversation, it reopens where you left it, and an arrow at the bottom counts the messages newer than where you are. Press it to jump to the latest.

## In short

- One composer everywhere. Enter sends on a computer; formatting is plain marks drawn formatted.
- Emoji by picker, by `:shortcode:` or by typing a face in letters.
- Press and hold, right-click, or hover on a computer for reactions, replies, threads, edits and the rest.
- Up in an empty box edits your last message, except in texts, which can only be corrected.
- Schedule from Send's hold menu; snooze a message from its own menu.
- Smart replies and reminders are worked out on your device, where it can.
