# Uplink Admin

An Uplink account's circles and spaces, looked after from a window of their own, with Uplink's own screens: circles
the account owns or helps run, its own spaces, and spaces websites made with the SDK (`<uplink-chat>`), by their link
and owner's key. In a browser at satellite.im/app/admin/, in place of the SDK's dashboard (satellite.im/sdk/admin
sends there), and as a desktop app.

```
cd apps/admin
flutter run -d macos
flutter test                    # --update-goldens writes test/shots/admin-*.png

node tool/build-web.mjs --admin                          # from the checkout's top: build/web-admin
node tool/deploy-site.mjs --admin build/web-admin        # the site, and this at satellite.im/app/admin/
```

## How it looks

bluebulls' blueprint (lib/ui/blueprint.dart): a drafting sheet in the dark under a faint grid, cool grey linework, a
steel blue used sparingly, square corners, flat hard shadows, compact controls, panels framed by hairlines with
registration marks on their corners and headed in small mono capitals; and as much on one screen as fits (the
overview's figures, circles and spaces as tables, who is here and who is banned beside them). It is laid over
Uplink's stylesheets as a look of its own (`data-theme-preset='blueprint'`), always dark, so Uplink's own screens shown
here are drawn in it too. The icon is art/app-icon.png; `python3 tool/admin_icon.py [picture]` writes the Mac's,
Windows' and the browser's from it.

## What it does

- **Overview**: how many circles, spaces and people, who is here now and who is banned; a card for each circle and
  space.
- **People**: everyone seen in the circles it looks after, found by name or id. Each one's circles and roles, and
  kicking, banning and unbanning them in one circle or banning them from every one at once ("Ban from all").
- **A circle**: Uplink's circle settings (`CircleSettingsPage`, embedded: overview, roles and permissions, plugins,
  members with kicks and bans, invites, the welcome, paid entry, spaces, leaving or deleting it), and its spaces' chats,
  where messages are deleted and people muted as in Uplink.
- **A space of the account's own**: its people, roles and bans (`RolesScreen`), who may post (everyone, comments only,
  only roles), the link and the HTML to put it on a website, and its chat.
- **A space made with the SDK**: the same, opened as its owner by the key the site made it with, plus the name posts
  from here go under and forgetting it on this computer.

Which circles count (`managedCircles`, lib/admin_model.dart): those it owns, those whose owner made it an admin, and
those where a role lets it change the circle, its spaces or its roles. Not one where it may only invite.

## A device of the account

It signs in as Uplink does on a second computer (`SignInScreen`: username and password, recovery words, or a code
the phone scans), and becomes another device of the account. It keeps a folder of its own, never Uplink's, so the two
never read or delete each other's:

- macOS `~/Library/Application Support/Uplink Admin`
- Windows `%APPDATA%\Uplink Admin`
- Linux `$XDG_DATA_HOME/uplink-admin` (`~/.local/share/uplink-admin`)

`UPLINK_ADMIN_DIR` names another (a second copy, a test). The account's keys are kept in a file there
(`StandaloneCalls(keychain: false)`), as Uplink keeps them on Windows and Linux; the per-device folders Uplink keeps
elsewhere (`keptDir`) go under `kept/` in it (`keptBase`, lib/net/kept_files_io.dart). The SDK spaces, owners' keys
and all, are in `sdk-spaces.json`, readable only by the computer's person (mode 600).

It starts only what looking after circles needs (lib/boot.dart): the relay, the account's spaces and circles, the
profile and the account. Not friends, direct messages, the Claude chat, notes or files: those are Uplink's, and a
second device answering them would answer twice.

## Where it sits

Like Uplink Relay (apps/relay), a Flutter app of its own depending on the app (`ghost_messaging`) by path, so its
screens are Uplink's own code rather than copies. It doesn't run `desktopMain`, which needs Uplink's native code (the
Keychain, its window channels); it boots as Uplink does on its own (lib/main.dart), with a restart and a way to open
links of its own.

The app's stylesheets, words, art and fonts are reached through `assets`, a link to the app's own folder. A Windows
checkout makes links only where Git's `core.symlinks` is on; a build there without it needs the folder copied in.

In a browser it starts from lib/start_web.dart (lib/main.dart picks the half): its own store and tab lock
(`browserKeptName = 'uplink-admin'`, beside Uplink's 'ghost-messaging' on the same site), the SDK spaces sealed in
that store (lib/sdk_keep_web.dart) where the computer keeps a file (lib/sdk_keep_io.dart). It is served inside Uplink's
web app's folder, under that block's headers and policy, so its page (web/index.html) carries Uplink's policy word for
word, and Uplink's own password worker and loader (test/web_page_test.dart holds both). The flutter section of
pubspec.yaml is the app's own (test/pubspec_test.dart), since its assets and fonts are the app's. One site, one
browser store per page but one origin: signing out of Uplink in a browser clears what the site keeps there
(`Clear-Site-Data`), Uplink Admin's sign-in with it.

Not yet: a release script for the desktop app (tool/release*.mjs build Uplink and Uplink Relay, not this).
