/**
 * Uplink in a few plain facts, for readers that quote rather than browse: AI agents and search (Matt, 2026-12-10, of
 * "what improvements can we do to the website to support indexing by AI agents": "do the other 9 items").
 * tool/build-docs.mjs writes them as the page /about/ ("Uplink at a glance") and at the top of /llms.txt, so the two
 * say the same. Every fact here is one the site or the docs already state; change it there and here together.
 *
 * ORIGIN is the site's own name for itself: canonical links, the sitemap, llms.txt and the pages' structured data all
 * use it. The site moved its home to uplinkmessenger.com (the Provenance section, 2026-12-10); satellite.im serves the
 * same pages and stays the apps' name for now.
 */
export const ORIGIN = 'https://uplinkmessenger.com';

export const NAME = 'Uplink';
export const SUMMARY = 'Uplink is a free, open-source messenger for private text, voice and video, on Android and on Mac, Windows and Linux computers. Chats and calls with friends are encrypted on the device before they leave it, so the relays that carry them pass them along and can\'t read them. It is made by Satellite.im.';

// Each fact is Markdown (links as [words](/path) on the site, made whole where they are written).
export const FACTS = [
  {
    title: 'What it is',
    items: [
      'One app for the people you talk to: texts (SMS and picture messages on Android, as the phone\'s texting app or beside it), chats and calls with friends on Uplink, and circles: groups with spaces for chat, voice and files.',
      'Calls carry voice in stereo at up to 510 kb/s and video up to 4K. Files go whole, tens of gigabytes at a time.',
      'One inbox: WhatsApp, Telegram, Signal, Matrix, Discord, Messenger, Instagram, X, Slack and RCS (Google Messages) chats can sit beside your texts, each network linked once. Messages only, not their calls. See [Telegram, Signal and more](/docs/networks/) and [the browser extension](/docs/browser-extension/).',
      'Also: a shared folder for every group, folder sync on a computer, multi-track call recording (a track per voice, everyone asked first), plugins from a reviewed Marketplace, spam filters and live captions, all on the device.',
    ],
  },
  {
    title: 'Where it runs, and what it costs',
    items: [
      'Android (an APK from the site), Mac, Windows, Linux (.deb for Ubuntu and Debian, .tar.gz for any other), and in a browser with nothing to install. A computer pairs with your phone by scanning a code.',
      'Free, downloaded straight from [the site](/#get). The apps keep themselves up to date.',
      'Signing up needs no phone number.',
    ],
  },
  {
    title: 'Encryption',
    items: [
      'Standard, well-studied algorithms: AES-256-GCM for every message, file and backup; P-256 ECDH to agree keys; ML-KEM-768 post-quantum key exchange beside P-256, on by default for messages with friends since 0.13.18; HKDF-SHA256; ECDSA P-256 signatures; DTLS-SRTP for voice and video.',
      'Forward secrecy: a one-time key for every message, and a new key on each device every six hours, deleted after 38 days. A circle\'s key changes every week and whenever someone is banned or kicked.',
      'Calls and link previews can go through the relay so people you call don\'t see your IP address, and Tor (Arti) is built in to hide it from the relay too.',
      'What the relays can still see: which installs talk to each other and when, and your device\'s network address unless you hide it from the relay. Never what you write, your files or your password. See [What the server sees](/docs/privacy/#server) and [Post-quantum encryption](/docs/post-quantum/).',
    ],
  },
  {
    title: 'The network',
    items: [
      'Twenty relays on six continents, linked to each other: use the nearest, and friends on any of them still reach you. A space\'s last month waits on the relay, still sealed, for whoever was away.',
      'Anyone can run a relay: [Uplink Relay](/docs/host-relay/) on a Mac or a server for your circles, or [a whole one of your own](/docs/self-hosting/). See [Uplink\'s relays](/docs/relays/).',
    ],
  },
  {
    title: 'Open source, and who makes it',
    items: [
      'The app, the relay and these docs are open source on GitHub at [UplinkMessenger](https://github.com/UplinkMessenger), under the MIT licence; the helpers that link other chat networks are AGPL-3.0, as the mautrix libraries they are built on.',
      'Made by Satellite.im, led by Matt Wisniewski from the start.',
      'For developers: the [Uplink SDK](/docs/sdk/) (TypeScript, Rust, Go and Dart, and a command line), the app\'s API and the relay\'s, and plugins. See the [developer docs](/docs/developer/).',
    ],
  },
  {
    title: 'Stardust and Monad',
    items: [
      'Stardust (SDUST), Uplink\'s token, its wallet, paid circles and VPN data run on Monad. Messages never touch a chain. For now Stardust and MON in Uplink are test coins on Monad\'s testnet, worth nothing.',
    ],
  },
];

/** The facts as Markdown, links made whole. */
export function factsMarkdown() {
  const whole = (s) => s.replace(/\]\(\//g, `](${ORIGIN}/`);
  return FACTS.map((f) => `## ${f.title}\n\n${f.items.map((i) => `- ${whole(i)}`).join('\n')}`).join('\n\n');
}
