# 21. Appearance

Everything about how the app itself is drawn lives in one place: **Settings › Appearance**. That page holds the look, light or dark, the colour of your bubbles, the size of the words and the font. Under it, in the same folded group, are Language, Chat background, Emoji, Effects and Sounds. This chapter goes through them in the order you meet them. As everywhere in Settings, the search box at the top finds any of these choices by name, so you never need to remember where one lives.

One thing to know before you start: nearly everything here is kept on the device you set it on. Your phone can be in Lamplight while your computer is in Sharp. The exceptions are said as they come: what your profile wears follows your account, and a chat background can be shared with the people in that chat.

## The two looks

A look is the whole character of the app: the shapes of its cards and buttons, its corners, its type, and its palette. Uplink has two.

- **Uplink** is the app's own look, the one it opens in. In its dark half it is drawn in what the team calls Graphite (more on that below). In its light half it is an off-white page with soft cards.
- **Sharp** is the same app with square corners, tighter edges and a more technical feel. Some people find it easier to scan.

Tap one to use it. Each brings its own colour for your bubbles, which you can still change.

<figure>
<m-screen title="Appearance" back>
  <m-section title="Look"><m-row icon="ghost" hue="indigo" label="Uplink" hint="The app's own look" value="In use" tap/><m-row icon="square" hue="indigo" label="Sharp" hint="Square corners, tighter edges"/></m-section>
  <m-section title="Theme"><m-tabs items="System|Light|Dark" active="System"/></m-section>
  <m-section title="Textures"><m-row icon="ghost" hue="indigo" label="Uplink" hint="The look as it comes, with no pack"/><m-row icon="cloud" hue="indigo" label="Mist" hint="A pale aqua page with deep teal ink"/><m-row icon="lightbulb" hue="indigo" label="Lamplight" hint="Warm words on a brown-black page, for reading late"/></m-section>
</m-screen>
<figcaption>Settings › Appearance: the two looks, the theme, and the look's texture packs.</figcaption>
</figure>

If you have used Uplink for a while you may remember two more, Dial-Up and Runestone. Both were retired in 0.13.11. A device that was set to either one opens in Uplink now, and nothing else about it changes. Runestone's downloadable resource packs went with it, so the app no longer fetches anything from outside to draw itself.

### Theme: light, dark or the system's

Both looks have a light and a dark half. **Theme** chooses between them: **System** follows your phone or computer (and changes with it at sunset, if your device does), **Light** always draws the light half, and **Dark** always the dark one.

### Graphite

Since 0.13.10, Uplink's dark half is not black but a soft graphite. Each part of the window is its own shade, so the app reads as layers rather than one flat sheet:

| Part | Shade |
|---|---|
| The open page, where a chat is | a graphite grey, #141414 |
| Cards and fields | a step lighter, #1E1E1E |
| The side list of conversations | darker, #0E0E0E |
| The rail of circles at the far edge | nearly black, #080808 |

A hairline separates the rail from the list. Conversation rows have no dividers between them: a row you point at, or the one open, becomes a card with soft corners, and the open one carries a bar in the look's ink colour. On Android, the bar at the top with the time and the battery is one colour with the page, so nothing splits the screen under it.

The light half is a quiet off-white (#F8F8F8) with the same arrangement of tones.

> **Note.** A call is the one place that ignores all of this. Whatever look you use, a call's own page is black, so faces and video stand out the way they would on a television. A chat beside the call keeps your look.

### Textures

Under the looks, **Textures** lists the packs of the look you are using. A pack is a different set of colours drawn on the same shapes. The first row is always the look as it comes.

Uplink has two packs:

- **Mist**: a pale aqua page with deep teal ink, always light.
- **Lamplight**: warm words on a brown-black page, made for reading late, always dark.

A look remembers its pack. Choose Sharp, come back to Uplink, and it is still in Lamplight if that is where you left it. Sharp has no packs yet.

## Your bubbles

**Bubbles** sets the colour of the messages you send. Each look and pack comes with one, but you can pick another from the palette. The colour also tints Send and anything that is chosen, so the app feels like yours.

Other people's bubbles are drawn in the look's surface colour, so they are always easy to tell from yours.

## Text: size and font

### Text size

**Text size** scales every word in the app, not only messages: names, settings, buttons, menus and the composer. It runs from 80% to 150% in steps of 5. The app is laid out to hold together at every step, and call tiles, nameplates and the members list follow it too. If you need words larger than 150%, your device's own text-size setting adds to this one.

### The Readable font

Under **Text**, **Font** can be set to **Readable**. That draws everything in Atkinson Hyperlegible Next, a typeface designed so that no two letters are easily confused: capital I, small l and the digit 1 all look different, as do O and 0, and b and d are not mirror images of each other. Many people with dyslexia or low vision find it easier to read, and plenty of others simply prefer it.

Readable replaces the look's own font everywhere, including in a look you made yourself. Code in messages, written between backticks, keeps its fixed-width font so columns still line up.

<figure>
<m-screen title="Appearance" back>
  <m-section title="Text"><m-row icon="type" hue="slate" label="Font"/><m-tabs items="Default|Readable" active="Readable" tap="Readable"/><m-row icon="baseline" hue="slate" label="Text size" value="115%" chev/></m-section>
</m-screen>
<figcaption>The Readable font and the text size, which scales every word in the app.</figcaption>
</figure>

## Making a look of your own

If neither look suits you, make one. Tap **Make your own look** and choose four colours:

| Colour | What it paints |
|---|---|
| Background | the page behind everything |
| Surface | cards, fields and other people's bubbles |
| Text | the words |
| Accent | your bubbles, Send, and whatever is chosen |

Choose **Light** or **Dark** as well. A look you make is always drawn that way, whatever your device is set to. The preview at the top changes as you go. Give it a name and tap **Keep it and use it**. The app works out every other shade (pressed buttons, dividers, faint text, hover states) from your four colours.

There is one rule: the app won't keep a look whose words can't be read on its background or its surface. If you pick pale grey text on a white page, it tells you, and asks for a darker or lighter text colour. This is not fussiness. A look that can't be read can't be fixed either, because you would not be able to read the button that changes it.

Your looks sit after the app's own in the row of looks. Tap one to use it. Tap the one in use to **Edit** it, **Copy its code to share**, or **Remove** it.

<figure>
<m-screen title="Make your own look" back>
  <m-field label="Name" value="Harbour"/>
  <m-section title="Colours"><m-row icon="swatch-book" hue="slate" label="Background" value="#0B0B0C" chev/><m-row icon="swatch-book" hue="slate" label="Surface" value="#1E1F24" chev/><m-row icon="swatch-book" hue="slate" label="Text" value="#F4F1EA" chev/><m-row icon="swatch-book" hue="teal" label="Accent" value="#0C7F7A" chev/></m-section>
  <m-tabs items="Light|Dark" active="Dark"/>
  <m-btn kind="primary" tap>Keep it and use it</m-btn>
</m-screen>
<figcaption>Four colours and light or dark make a whole look; the app works out every other shade.</figcaption>
</figure>

### Sharing a look as a code

A look travels as a short code that starts `GT1`, something like `GT1ARAUGBwiK-bq8Hqi90R1c2s`. Copy it from the look's menu and send it to anyone.

To use one someone sent you, copy the code, or the whole message it is in, and tap **Paste a look's code**. You see the look first and can change it before you keep it.

A code holds four colours, light or dark, and a name. Nothing else. It cannot run anything or change anything but colours, so taking a code from a stranger is safe. A code that isn't a look, or whose words couldn't be read, is turned away.

### Sharing a look as a file

A look can also be saved as a file ending in `.uplinklook`, and opened from one. A look file holds more than a code: as well as the four colours, light or dark and the name, it carries the font (so a look can insist on Readable) and any custom CSS you were using beside it.

Look files are plain text in a format anyone can read and edit by hand, which makes them good for keeping looks in a folder, sharing them on a forum, or tweaking a colour without the app. When one is opened, every part is checked strictly: colours must be proper colours, the font must be one the app has (one that only a newer version knows is passed over, and the app says so), and the CSS is taken as text only and checked line by line before it is used, as described next. Files from older builds, ending `.ghostlook`, still open.

## Custom CSS

For people who want to go further than four colours, **Settings › Appearance › Custom CSS** takes a stylesheet of your own and lays it over the look in use. A switch turns it on and off without losing what you wrote.

It helps to know how this works, because it is not a web page. Uplink is drawn by widgets that read named values, the same custom properties its own stylesheets set: things like `--app-accent` for the accent colour or `--glacier-radius-md` for the size of a medium corner. So the CSS that does anything here is rules that set those properties, for example:

- `:root { --app-accent: #ff5c8a; --glacier-radius-md: 2px; }` gives you pink accents and nearly square corners.
- `:root[data-theme='dark'] { --app-paper: #101418; }` changes the page colour in the dark half only.

Ordinary CSS that does not set one of these values (`color: red`, a rule about `button` or `div > p`, an `@media` block) is read by nothing. The editor says which rules were not used and why, rather than silently ignoring them.

What you write is put above the app's own rules, as your own stylesheet should be. Two safeguards keep you out of trouble:

- Each value is tried on the light page and the dark page before it is used. A value the app can't read as what it expects (a word where a colour is needed, a colour where a length is) is left out and named.
- Text that would no longer be readable on the page is left out the same way. The switch that turns custom CSS off can therefore always be seen.

The editor holds up to 20,000 characters and 400 declarations, which is far more than anyone needs to restyle the whole app.

<figure>
<m-screen title="Custom CSS" back>
  <m-section><m-row icon="braces" hue="indigo" label="Use my CSS" hint="Laid over the look in use" switch="on" tap/></m-section>
  <m-area label="Your CSS" value=":root { --app-accent: #ff5c8a; --glacier-radius-md: 2px; }"/>
  <m-p>1 rule left out: color: red is read by nothing here.</m-p>
</m-screen>
<figcaption>Custom CSS sets the app's own named values, and says which rules it left out and why.</figcaption>
</figure>

## Profile picture borders by messages

One switch on the Appearance page concerns what other people wear rather than your look. In a space's chat, each message has the sender's picture beside it, and many people wear a border round their picture (see the next chapter). Those borders show all the time by default. Turn **Profile picture borders** off to see one only while your pointer is over that picture. On a phone, borders are not drawn by messages in a chat at all, to keep things calm on a small screen.

## Language

**Settings › Language** sets the language the app speaks. **Automatic** follows your device's language where the app has it, and English otherwise. You can also choose one yourself. The change takes effect at once, on every page.

Uplink speaks twenty-eight languages: English, Arabic, Bengali, Chinese (Simplified), Dutch, French, German, Greek, Hebrew, Hindi, Indonesian, Italian, Japanese, Korean, Marathi, Persian, Polish, Portuguese, Russian, Spanish, Swahili, Tamil, Telugu, Thai, Turkish, Ukrainian, Urdu and Vietnamese.

A few things stay as they are whatever you choose. Words the app puts together as it goes, such as a name, a count or a date, may stay in English where they have not yet been translated, and so may very new features. Only what you see changes: messages, names, and everything sent to other people are left exactly as they were written.

<figure>
<m-screen title="Language" back>
  <m-section><m-row icon="languages" hue="indigo" label="Automatic" hint="Follows this device: English" value="In use"/><m-row icon="languages" hue="indigo" label="العربية" hint="Arabic, right to left"/><m-row icon="languages" hue="indigo" label="Español" hint="Spanish" tap/><m-row icon="languages" hue="indigo" label="日本語" hint="Japanese"/></m-section>
</m-screen>
<figcaption>Settings › Language: Automatic, or any of twenty-eight languages.</figcaption>
</figure>

### Right to left

In Arabic, Hebrew, Persian and Urdu the whole app is mirrored. The rail of circles moves to the right edge, the list sits beside it, back arrows point the other way, and swipes, drag handles and menus follow the reading direction. Messages from you sit on the left. A message written in a left-to-right language keeps its own direction inside a mirrored app, so a quote in English still reads correctly in the middle of a Hebrew conversation.

A few things deliberately do not mirror: a safety number's digits always read left to right, because they must be compared digit for digit with someone using the app in another language.

## Chat background

**Chat background** puts a picture or pattern behind your conversations. You can set one for every chat at once here, or a different one for a single chat from that chat's settings.

A single chat's background can be shared. If everyone in a conversation uses Uplink, setting a background there offers to set it for them too, so you all see the same wall behind your messages. People who do not use Uplink see nothing of it.

## Emoji

**Emoji** sets the style emoji are drawn in. The choices are **This phone's** (or this computer's: whatever your system draws), **Noto** (Google's), **Twemoji** (the set Twitter made), **OpenMoji** (an open, hand-drawn set) and **Outline**, a single-colour line style that sits quietly in text.

The style is yours alone. Someone else sees your emoji in whatever style they chose. A message of one to three emoji and nothing else is shown much larger, about four to five times the size of text, in every style.

The same page holds the switch for emoticons: faces typed as letters, like `:D`, `:P`, `;)` or `<3`, turn into emoji as you type the space after them. It is on by default and never touches links, times, code, words that happen to contain the letters, or pasted text.

## Effects

Messages can set off full-screen effects over a conversation: balloons, confetti, fireworks, lasers, love hearts, snow, a spotlight and more. There are twenty, drawn from those iPhones, Google Messages and Uplink itself use. They are set off three ways:

- by a phrase in a message, matched as whole words: "happy birthday", "congratulations", "good night", "happy new year" and others;
- by a message that is nothing but emoji, with one of the key emoji among them (a balloon, a party popper, a heart);
- by reacting to a message with one of those emoji, which plays the effect for everyone in the chat.

There are also bubble effects, which change how one message arrives rather than painting the screen: **slam**, **loud**, **gentle** and **invisible ink** (which stays blurred until you touch it).

Effects travel as plain words, so they work with people on other apps. When an iPhone sends a message with an effect to a phone that can't play it, it writes "(sent with Lasers)" at the end. Uplink reads that, plays the effect, and hides the note.

**Settings › Effects** turns them off if you would rather have none. Where your device is set to reduce motion, effects are quieter or still.

## Sounds

Uplink's sounds are one family, called Satellite HUD: seventeen short, quiet tones for a call ringing in and out, muting and unmuting, deafening and undeafening, someone joining, connecting and disconnecting, moving between calls, push to talk on and off, a screen share starting and ending, a new message, a message that failed and a notification.

**Settings › Sounds** keeps it simple:

- a switch for all of them;
- a list where you can play each one to hear it;
- the loudness of the quieter sounds.

By default everything except ringing and a new message plays at a third of full loudness, so the app is heard but never shouts. Some sounds were deliberately removed because nobody needed them: reactions, a copied code, someone leaving, and your computer finding your phone are all silent.

<figure>
<m-screen title="Sounds" back>
  <m-section><m-row icon="volume-2" hue="amber" label="Sounds" switch="on"/><m-row icon="sliders-horizontal" hue="amber" label="Quieter sounds" value="33%" chev/></m-section>
  <m-section title="Hear them"><m-row icon="phone-call" hue="amber" label="Ring in" chev/><m-row icon="mic-off" hue="amber" label="Mute" chev/><m-row icon="user-plus" hue="amber" label="Someone joined" chev/><m-row icon="message-square" hue="amber" label="New message" chev tap/></m-section>
</m-screen>
<figcaption>Settings › Sounds: one switch, the loudness of the quieter tones, and a list to hear each.</figcaption>
</figure>

Ringtones for calls and the sound a text makes on Android are your phone's own, set in its settings.

---

That is the app's own appearance. The next chapter is about how you appear: the Stardust you collect, the badges you may be given, and the pieces you wear.
