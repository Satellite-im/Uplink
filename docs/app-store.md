# The App Store build (iPhone and iPad)

Matt, 2026-12-03: "strip back Uplink to build an iOS and iPad version of the app that will get approved by apple ...
the same app but maybe with a build flag to disable features, the goal is to get our core features working and not
worry as much about the specific connections to apps which skirt the line of ToS".

It is the same app built with `--dart-define=GHOST_STORE=appstore` (lib/store_build.dart). Every other build (Android,
the computers, the browser, an iPhone built without the flag) is unchanged.

```
tool/build-ios-store.sh            # the .ipa for App Store Connect, in build/ios/ipa
tool/build-ios-store.sh sim        # the Simulator, against Uplink's relay
tool/build-ios-store.sh sim-local  # the Simulator, against a relay on this Mac (port 8787)
```

The flag is a constant, so a release build leaves out everything it gates. App Review reads a feature that is there
but switched off as a hidden one (2.3.1), so nothing left out can be turned back on by any switch, developer mode
included. Tests draw the app as the store build with `StoreBuild.testAs(true)` (test/store_build_test.dart).

## What it keeps

Everything Uplink is for: friends by username, messages and groups sealed end to end, circles and their spaces
(chat, files, polls, voice), voice and video calls, screen sharing, recording a call and Scribe, live captions,
translation, the soundboard, watch together, game activity, the account (username, recovery words, password, devices),
the looks and fonts, folder sync, report, block, and Share feedback. Avatar frames and nameplates already bought stay
worn, and other people's are drawn.

## What it leaves out, and why

Each with the guideline it would fail. The Settings sections and built-in plugins are listed, with these reasons, in
`StoreBuild.sectionsLeftOut` and `StoreBuild.pluginsLeftOut`.

| Left out | Where | Why |
| --- | --- | --- |
| Other networks: Telegram, Signal, WhatsApp, Matrix, Google Messages, Discord (the inbox, Settings › Connections, their plugins, Discord servers in the rail) | lib/inbox/inbox.dart, lib/voice/discord.dart, lib/ui/shell.dart | They sign in to other companies' services as the person, through unofficial clients and helpers, which their terms forbid (5.2.2, 5.2.3); Signal and WhatsApp through a helper on another device. |
| Texts, the default SMS app, encrypted texts, Ghost Keyboard | Settings: texts, android, encryption, keyboard | Android's own; an iPhone gives apps no texts, and naming another phone platform is turned down (2.3.10). |
| Stardust: the shop, the balance chip, Send stardust, the Stardust peek on a profile, levelling up a piece, "More in the shop", the bug bounty wording, the 0x address after sign-up | lib/ui/shop_page.dart, conversations.dart, thread.dart, profile_bubble.dart, cosmetics_picker.dart, feedback_screen.dart, account_screens.dart | A currency bought and spent outside In-App Purchase for digital goods (3.1.1), earned for actions (3.2.2), and tied to crypto (3.1.5). It can come back as In-App Purchase later. |
| Wallet (ETH and USDC) | plugin `wallet` | Crypto wallets only from an organisation's account, and crypto in chats is looked at hard (3.1.5). |
| Claude in a circle, Notion | plugins `claude`, `notion`, lib/circles/claude.dart | Members' messages go to an outside AI without each member agreeing first (5.1.2(i)); Notion's token is shared with every member. |
| Voice changer | plugin `voicechanger` | Recordings go to ElevenLabs, an outside AI (5.1.2(i)). |
| Spotify DJ | plugin `spotify` | Spotify's sound captured and played to a call, which Spotify's terms forbid (5.2.3). |
| Codes, Kinds, Spam, Strangers, Cleaner, Quiet hours | plugins `codes`, `kinds`, `spam`, `strangers`, `cleaner`, `quiet` | They work on texts, which this build has none of: listed, they would be features that do nothing (2.1, 4.2). The Marketplace features Translate, Watch together and Record call instead. |
| Human check | plugin `humancheck` | Sent from the person's account on another network, which this build has none of. |
| Updates | Settings › Updates, What's new, the update card over the conversations, the look for a newer version as the app opens and as each page does, every update call (lib/sms.dart, lib/main.dart, lib/ui/conversations.dart) | The app downloading and installing itself; the App Store updates an App Store app (2.5.2, 2.4.5). |
| Developer mode, the app's API, Admin | Settings: developer, api, admin; lib/app_state.dart, lib/api | A hidden switch (2.3.1) that turns on scripts driving the app (2.5.2) and handing out Stardust. |
| Resource packs | lib/packs/resource_pack.dart | Drawn from a game's own pictures: someone else's work (5.2.1). The looks are drawn in plain stone. |
| curl sync | lib/inbox/curl_sync.dart | Fetches and shares other apps' sign-ins. |
| The Alpha pack's gift sheet ("Thanks for testing Uplink early") | lib/ui/pack_gift.dart | Reads as a test version (2.2). The pack is worn all the same. |
| Linked accounts that are "Coming soon", or that the relay can't sign in to yet; the Address (0x…) row; the texts' Encryption key | lib/ui/me.dart, lib/ui/account_screens.dart | Placeholders and features that don't work (2.1); an 0x address reads as a crypto wallet's (3.1.5). |
| The iPhone as a computer paired with an Android phone | lib/main.dart | Needs an Android phone (2.3.10); the iPhone is always a device of its own. |
| Signing in by scanning a code with a phone (the sign-in screen's Phone tab) | lib/ui/account_screens.dart | Only Uplink on an Android phone scans the code (2.3.10), and the screen said so. Username and password, or the recovery words, sign in. |

## What it adds

- **Delete your account**, in Settings › Me › Account on an iPhone or iPad (5.1.1(v)): `Account.deleteAccount` gives up
  the username, deletes the account and both its blobs from the relay (`acct-delete`, signed by the account's key),
  and wipes the device. It is on every iPhone and iPad build, not only the store's.
- **Terms of use**, agreed to on the sign-up page ("By continuing you agree to ..."), with links to
  satellite.im/docs/terms and satellite.im/docs/privacy (1.2). The page is docs-src/pages/terms.html.
- **Block** in one step, not only after a report (1.2): on an Uplink person's card (with Unblock), in the settings of
  the conversation with a friend (and Unblock there once blocked), on a friend's menu in Contacts (held), and undone in
  Settings › Blocked. On every build.
- **The conversation settings on a device of its own** no longer speak of a phone or texts: no "Number copied", no
  "on this computer", no Encryption row about the phone's keys (a friend's messages are always sealed), and no "as a
  text only where it can't". Every iPhone and computer that isn't paired with a phone.
- **Settings › Me** has no Number row or encrypted texts' key, and "Remove everything about me" speaks of this device
  and no number. Settings › Appearance's Bubbles no longer calls Uplink's colour Ghost Keyboard's anywhere but on the
  Android phone.
- **Photos on an iPhone or iPad**: a circle's + offers Photos beside Poll, and a friend's + offers Photos (Photos'
  own picker, no library permission); each goes under its own name, never the copy's. A friend's own picture is their
  face in conversations, in a circle when they are away, and in a call's bar, list and person sheet.
- **Settings › About** on the iPhone in this build, with Privacy policy and Terms of use (5.1.1(i)), and no "What's
  new" or version tapping.
- **ios/Runner/PrivacyInfo.xcprivacy**, the privacy manifest, in the Runner target's Resources.
- The camera and local network permission strings no longer speak of pairing an Android phone.
- VoiceFx's DeepFilter (noise suppression) is linked on the Mac only: its xcframework has no iOS slice, which kept the
  iPhone from building at all.

## App Store Connect

The app is **Uplink Messenger** (Apple ID 6842636103, SKU uplink-ios), made 2026-12-03 for the bundle id
com.infamousvague.ghostmessaging, which was registered then with Push Notifications. "Uplink" was taken; the name
under the icon stays Uplink (CFBundleDisplayName). Filled in from the listing below: the subtitle, the promotional
text, the description, the keywords, the support URL (satellite.im/docs/) and marketing URL (satellite.im), the categories,
and the screenshots: six for iPhone in the required 6.1"/6.3" slot (1206x2622, build/app-store-shots/iphone-6.3,
scaled from the 6.9" originals; Apple scales them to every other iPhone) and three for iPad 13". Nothing has been added
for review.

**App Privacy**, as the manifest says:
- No tracking.
- Collected and linked to the person, not for tracking: User ID (the username; app functionality and analytics), Name
  (the name shown; app functionality), Product Interaction (usage events to PostHog; analytics, off in Settings ›
  Share usage), Customer Support (Share feedback).
- Not collected: messages, pictures, files, calls, circles (sealed end to end; the relay can't open them).

**Review notes** (suggested): Uplink is an end-to-end encrypted messenger. Sign up needs only a username. To try
messages and calls, add the review friend account `@<a username Matt makes>`, which accepts friend requests, or sign up
on two devices. Report is on a long press of any message and on a person's card; Block is in the conversation's
settings (the gear at the top of a chat), on a person's card, and on a friend held in Contacts; Delete your account is
in Settings › Me › Account; the terms are agreed to at sign-up.

## The listing (a draft for Matt)

Only what this build has: no other networks, texts, Stardust, the wallet or updates, and no other phone platform named
(2.3.10). The soundboard is not featured. Nor is folder sync, which runs on computers only, or sending any kind of
file: an iPhone or iPad picks from Photos (lib/files/file_platform.dart `canPickPictures`).

- **Name:** Uplink Messenger ("Uplink" is taken in the App Store)
- **Subtitle** (30): Private chats, calls & circles
- **Promotional text** (170): Messages, photos and calls, sealed end to end. Start a circle for your people, and
  record a call with every voice on its own track.
- **Keywords** (100): messenger,encrypted,private,chat,voice,video,calls,group,circles,files,sync,secure,friends
- **Category:** Social Networking (secondary: Productivity)
- **Description:**

  > Uplink is a messenger for the people you actually talk to. Everything you send is sealed end to end, so only the
  > people in the conversation can read it.
  >
  > PHOTOS AND FILES
  > Send photos to a friend, sealed like your messages, and open the files your circle shares.
  >
  > CALLS, RECORDED YOUR WAY
  > Voice and video calls, one to one or with the whole circle. Share your screen, turn on live captions, and record a
  > call with every voice on its own track. Scribe writes up what was said.
  >
  > CIRCLES
  > A circle is a home for a group: chat, files, polls and voice rooms, side by side. Invite people with a link.
  >
  > YOURS
  > Sign up with just a username. No phone number, no contacts uploaded. Pick a look and a font, wear an avatar frame,
  > and set a status for your friends.
  >
  > SAFE BY DESIGN
  > Report any message or person with a long press, block in one step, and delete your account from Settings at any
  > time.

## What is left to decide or do

These need Matt; none is done.

1. **Export compliance.** The app seals messages end to end with standard algorithms. Whether it qualifies for the
   exemption, and whether to put `ITSAppUsesNonExemptEncryption` in Info.plist so the question isn't asked at every
   upload, is a legal answer; France may need its own declaration.
2. **Age rating.** People write to each other freely, so the questionnaire's user-generated content answers apply.
3. **Reports within 24 hours.** Guideline 1.2 expects reports acted on within a day, and the terms page promises it.
   Closing an account and taking its username needs a tool on the relay for whoever reviews reports.
4. **A contact address.** 1.2 asks for published contact details. The terms page says Share feedback; an email address
   on the site would settle it.
5. **The terms page** (docs-src/pages/terms.html) needs reading, and the site deploying (tool/deploy-site.mjs), before
   the build goes to review: the sign-up links to it.
6. **Content filtering.** 1.2 also asks for a way to filter objectionable content. Messages are sealed, so a filter
   would be on the device; today there is report, block, leave and remove.
7. **What the relay keeps after a deletion.** `acct-delete` removes the account and its blobs, and the username is
   released first; the push token, the kept Stardust balance, the install's curl-sync blob and relayed mail waiting
   for the install are not purged by it. A relay command to forget an install would need a relay deploy.
8. **AGPL.** Uplink is AGPL-3.0. The FSF holds that the App Store's terms conflict with the GPL family for code
   others contributed; with every contributor's agreement, or code that is all Matt's own, it can be offered under
   other terms in the App Store.
9. **Push notifications** need nothing: Runner.entitlements says `aps-environment: development`, Xcode's App Store
   export signs it for production, and the app reads which from its profile and tells the relay
   (ios/Runner/DeskChannels.swift, relay/lib/pushes.dart). Worth one check on a TestFlight install.
10. **Screenshots and the listing** for iPhone 6.9" and iPad 13", which must show only what this build has. Taken
    2026-12-03 from the store build on Simulators against a relay on this Mac, with three made-up accounts (alex,
    jordan, maya) and a circle (Lake Crew): build/app-store-shots/iphone (1320x2868: a chat, a circle with a poll, a
    voice room, the Lamplight look, the profile card, the circle with its voice room, the conversations) and
    build/app-store-shots/ipad (2064x2752: the circle with a poll, the voice room with its chat, the Mist look). The
    pictures are emoji; nothing from Apple's sample photos. Uploaded; see App Store Connect above.
11. **The rest of App Store Connect**, each an answer for Matt: the copyright line; Content Rights (no one else's
    content); the age rating questionnaire (Messaging and Chat, User-Generated Content); App Privacy (as above);
    Pricing and Availability (free, and which countries: China mainland asks for a Security Assessment and an AIGC
    declaration, so leaving it out is simplest); App Review's contact details and a sign-in account, since it says
    sign-in is required; and a build, uploaded from `tool/build-ios-store.sh` with Xcode or Transporter.
