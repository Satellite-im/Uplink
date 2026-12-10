# Looks, colours and fonts

> The app's looks, making and sharing your own, and the Readable font.

How the app looks: one of its looks or one you make, light or dark, the colour of your bubbles, the size of the words, a font made for reading, and your own CSS. All in **Settings › Appearance**, with its parts **Language**, **Chat background**, **Emoji**, **Effects** and **Sounds**. How *you* look to others, your nameplate, name effect and borders, is [your look](https://uplinkmessenger.com/docs/shop/) on your profile.

*Picture of the app: Settings › Appearance.*

## Language

The app speaks twenty-eight languages: English, Arabic, Bengali, Chinese (Simplified), Dutch, French, German, Greek, Hebrew, Hindi, Indonesian, Italian, Japanese, Korean, Marathi, Persian, Polish, Portuguese, Russian, Spanish, Swahili, Tamil, Telugu, Thai, Turkish, Ukrainian, Urdu and Vietnamese. In Arabic, Hebrew, Persian and Urdu the whole app is mirrored, right to left; a message written in another language keeps its own direction. **Settings › Language**: **Automatic** follows your device's language where the app has it, and English otherwise; or choose one. It changes at once, on every page.

Most of the app is translated. Words the app puts together as it goes (a name, a count, a date) and anything not yet translated stay in English. Only what you see changes: messages, names and everything sent to other people are left as they were written.

## Looks

The app comes with two looks: **Uplink**, its own, and **Sharp**. Tap one to use it. Each brings its own colour for your bubbles, which you can still change under **Bubbles**. Both have a light and a dark half and follow **Theme**: System, Light or Dark.

| **Uplink** | Graphite: panels told apart by their shade rather than by lines, near-black in the dark (the page, a lighter card, a darker list and a darker rail still), off-white in the light, and the ink itself as the accent rather than a colour. The selected conversation is a soft card with a bar of ink at its side. |
| --- | --- |
| **Sharp** | High contrast: black on white or white on black, lines you can see, every grey readable to WCAG AA, and teal bubbles. Its dark half is true black, for OLED screens. |

Dial-Up and Runestone, and Runestone's resource packs, were retired in 0.13.11. If you were using one, the app opens in Uplink.

## Textures

Under the looks, **Textures** has Uplink's own packs: what it is drawn with. The first row is the look as it comes, with no pack. Tap a pack to use it.

| **Mist** | A pale aqua page with deep teal ink, and deep teal bubbles of your own. Always light. |
| --- | --- |
| **Lamplight** | Warm parchment words on a brown-black page, and amber bubbles, low on blue for reading late. Always dark. |

## Make your own look

Tap **Make your own look** and choose four colours. The preview at the top changes as you go.

| **Background** | The page behind everything. |
| --- | --- |
| **Surface** | Cards, fields and other people's bubbles. |
| **Text** | The words. |
| **Accent** | Your bubbles, Send, and whatever is chosen. |

Choose **Light** or **Dark** too: your look is always drawn that way, whatever your phone or computer is set to. You can also choose one of the app's fonts for it. Give it a name and tap **Keep it and use it**. The app works out every other shade from your four colours.

It won't keep a look whose words can't be read on its background or surface. Pick a lighter or darker text colour if it says so.

Your looks sit after the app's in the row of looks. Tap one to use it. Tap the one you're using to **Edit** it, **Copy its code to share**, or **Remove** it.

## Share a look

A look is shared as a short code that starts `GT1`, for example `GT1ARAUGBwiK-bq8Hqi90R1c2s`. Copy it from the look's menu and send it to anyone.

To use one someone sent you, copy the code (or the whole message it's in), then tap **Paste a look's code**. You'll see the look first, and can change it before you keep it.

A code holds four colours, light or dark, and a name. Nothing else: it can't run anything or change anything but the colours. A code that isn't a look, or whose words couldn't be read, is turned away.

### As a file

On a phone or a computer, a look can also be kept as a `.uplinklook` file: **Save it to a file** in the look's menu or its editor. The file holds the colours, light or dark, the name, the font, and your [custom CSS](https://uplinkmessenger.com/docs/appearance/#css) if you have some, written out so anyone can read and change it. **Open a look from a file** takes one in, shown first in the editor to keep or leave. A font this version doesn't have is passed over, and it says so. Files saved by older versions, `.ghostlook`, open too.

## Custom CSS

**Custom CSS** is a box to write styles of your own over the look in use. The app is drawn from variables, so CSS here sets those: the accent, the page, the corners, and anything else the app reads. Set them on `:root`, or on `:root[data-theme='dark']` for the dark page only.

```
:root {
  --app-accent: #ff5c8a;
  --glacier-radius-md: 4px;
}
```

- **Start from an example** fills the box with one, and **Copy every variable** copies every name the app reads with its value now, to paste and change.
- Press **Use it**. Anything that couldn't be used is listed under the box: rules about elements (`button`, `div`) and plain properties (`color: red`) do nothing, and fonts can only be ones the app has.
- **Use my CSS** switches it off and on again without losing it. It's kept on this device.

## Readable font

Under **Text**, set **Font** to **Readable** to draw everything in Atkinson Hyperlegible Next. It was made so that no two letters look alike (I, l and 1; O and 0; b and d), which many people with dyslexia or low vision find easier to read. It replaces every look's own font, including yours. Code in messages stays in its fixed-width font.

**Text size** is a slider from 80% to 150%, in steps of 5, for every word in the app, on top of your phone's own font size.

## Emoji, effects and sounds

| **Emoji** | The emoji set the app draws: **This phone's**, **Noto** (Google's), **Twemoji** (flat and bright), **OpenMoji** (hand-drawn outlines) or **Outline** (one colour, in the text's ink). What the other person sees is drawn by their own device. Also **Large emoji**: a message of one to three emoji and nothing else is drawn large, with no bubble. And **Profile picture borders in chats**: on, the border someone [wears](https://uplinkmessenger.com/docs/shop/) shows by their messages in a space; off, only while you point at their picture. |
| --- | --- |
| **Effects** | **Message effects**: confetti for "Congratulations", balloons for "Happy birthday" and eighteen more, played as such a message arrives or is sent. Each is listed with what sets it off; tap one to play it. |
| **Sounds** | The app's sounds, a set of its own called Satellite HUD: a new message, ringing, joining, muting, push to talk, a stream starting and more. A switch for all of them, and how loud the rest are next to a new message and ringing: 33% unless changed. Not in a browser. |
| **Chat background** | A background for every conversation, or one for a single chat from its settings. Where the other person has Uplink, they see it too. |

---

This page on the web: https://uplinkmessenger.com/docs/appearance/
