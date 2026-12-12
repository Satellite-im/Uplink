# Chrome Web Store listing — Uplink keys

Everything the Developer Dashboard asks for, ready to paste. The extension name, version and icon
come from the manifest (`src/manifest.ts`); the copy below is for the store listing and the
"Privacy practices" tab. Keep it in step with the manifest and `site/docs/browser-extension/`.

Upload artifact: a zip of `dist/chrome/`'s contents at the zip root, built from this repository for the live hub
(`wss://satellite.im/hub`): `npm ci && npm run build && (cd dist/chrome && zip -r -X ../../store/upload.zip .)`.
The version is `package.json`'s. Check this file against `src/manifest.ts` and `src/ghost/services.ts` before every
submission: what is declared here has to be what the code does (audit of 2026-12-11, L10).

---

## Product details

**Item name** (manifest `name`, ≤ 75 chars)
> Uplink — keys

**Summary / short description** (≤ 132 chars)
> Sign in to your chat networks once in your browser — every device on your Uplink account signs in too.

**Category**
> Social & Communication

**Language**
> English (United States)

**Detailed description**
> Uplink brings your chats — texts, Messenger, Instagram, Discord, X, Slack and more — into one app on
> every device you own. Those networks have no API for this: the app signs in with the session from a
> browser you're already logged into. Doing that by hand on every phone and computer (open a private
> window, copy a request as cURL, paste it in) is the tedious part.
>
> This extension removes it. Sign in to your Uplink account in the extension, then sign in to those
> networks normally in your browser. The extension reads that browser's own sign-in, seals it with a
> key only your devices hold, and syncs it to every device on your Uplink account — so they all sign in
> too, with nothing to copy or paste. When a login changes, it re-syncs within seconds. It can also
> hand a Google sign-in, made in a private window it opens for the purpose, to your devices to set up
> RCS through Google Messages.
>
> • Works with Messenger, Instagram, Discord, X and Slack, plus Google Messages (RCS) when you set it up.
> • As soon as you sign in to the extension, the networks this browser is signed in to are synced, and
>   kept in step from then on. Stop turns one off. The popup always shows which Uplink account they go to.
> • End-to-end sealed: the sign-ins are encrypted with a key derived from your Uplink account. Uplink's
>   relay only ever stores an unreadable blob — it never sees your logins.
> • What it reads: the sign-in cookies of those services' domains, and, for Discord and Slack, the
>   sign-in token their own pages send with their requests (the Authorization header of discord.com/api
>   requests; the `token` field of slack.com/api requests). Nothing else of a request, no page content,
>   no content scripts. No analytics, no tracking, no third-party servers.
> • Open source: github.com/UplinkMessenger/uplink-keys-extension.
>
> You need the Uplink app (satellite.im) and an Uplink account to use it.
>
> Uplink is an independent app and is not affiliated with, endorsed by, or sponsored by Meta,
> Messenger, Instagram, Facebook, Discord, X, Slack, or Google.

---

## Single purpose

> Capture the sign-in cookies that the browser already holds for the chat services Uplink
> supports (Messenger, Instagram, Discord, X, Slack, and — when the user sets it up — Google Messages), and sync them,
> end-to-end encrypted, to the user's own devices through the Uplink relay, so the user signs in once
> instead of on every device.

## Permission justifications

Paste each into the matching box on the "Privacy practices" tab.

**`cookies`**
> Reads the session cookies of the chat services you are signed in to — Messenger (messenger.com /
> facebook.com), Instagram, Discord, X, Slack, and, only if you set it up and only from the private
> window the extension opens for it, Google — including the httpOnly sign-in cookies that page scripts
> cannot read. These are what Uplink uses to sign in on your behalf, so they are sealed and synced to
> your other devices. No other site's cookies are read.

**`webRequest`**
> Discord and Slack sign in with a token that is not a cookie: their pages send it with their own
> requests. The extension observes (never blocks or changes) requests to `https://discord.com/api/*`
> and `https://*.slack.com/api/*` that those services' own pages make, and reads one value from each:
> the Authorization header (Discord) or the `token` form field (Slack). It is held in memory only
> (`chrome.storage.session`), only while you are signed in to Uplink in the extension, and is sealed and
> synced with that service's cookies. No other request, header, body or page is read.

**Host permissions** (`https://*.messenger.com/*`, `https://*.facebook.com/*`, `https://*.instagram.com/*`, `https://*.discord.com/*`, `https://*.x.com/*`, `https://*.slack.com/*`, `https://*.google.com/*`)
> Scoped to exactly the domains of the services the extension syncs. They are required for the cookies
> permission to read those sites' sign-in cookies, and for webRequest to see Discord's and Slack's own
> API requests. The extension runs no content scripts on these pages and reads none of their content.

**`storage`**
> Holds your Uplink account's identity key and sealing key so the extension can seal and sync without
> asking you to sign in each time. By default this is `chrome.storage.session` (in memory, cleared when
> the browser closes); it moves to `chrome.storage.local` only if you tick "Stay signed in on this
> computer". Your recovery words and password are never stored — they are used the moment you type them
> and discarded.

**Remote code**
> No. All code is bundled in the package (esbuild, un-minified so a reviewer can read it). The only
> network connection is a WebSocket to the Uplink relay (wss://satellite.im/hub) carrying sealed blobs.

## Data use declarations

- **Data collected:** Authentication information — the session cookies, and Discord's and Slack's
  sign-in tokens, for the user's own accounts on the services above; and the user's Uplink username,
  password (used once to sign in, never stored) and, where the account has one, phone number and texted
  code. Nothing else (no browsing history, no page content, no analytics).
- **How it's handled:** sealed on the user's device with a key derived from their Uplink account seed,
  then relayed only to the user's own devices. The relay stores one unreadable blob per account and
  cannot decrypt it.
- **Checkboxes:**
  - ☑ The item does not sell or transfer user data to third parties outside the approved use cases.
  - ☑ The item does not use or transfer user data for purposes unrelated to the item's single purpose.
  - ☑ The item does not use or transfer user data to determine creditworthiness or for lending.

**Privacy policy URL**
> https://satellite.im/docs/privacy/
>
> (Extension specifics — what it can and can't see — are at https://satellite.im/docs/browser-extension/.)

---

## Graphic assets (in `store/promo/`)

| Asset | Size | File | Required |
|---|---|---|---|
| Store icon | 128×128 | `icon-128.png` | yes |
| Screenshot | 1280×800 | `screenshot-1280x800.png` | yes (≥ 1) |
| Small promo tile | 440×280 | `tile-440x280.png` | optional, recommended |

Sources for the rendered images are in `store/promo-src/` (`screenshot.html`, `tile.html`); re-render
with `node store/render.mjs`. See `SUBMIT.md` for the step-by-step.
