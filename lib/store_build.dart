/// The App Store build of the iPhone and iPad app (Matt, 2026-12-03: "strip back Uplink to build an iOS and iPad
/// version of the app that will get approved by apple ... the same app but maybe with a build flag to disable
/// features, the goal is to get our core features working and not worry as much about the specific connections to
/// apps which skirt the line of ToS").
///
/// Built with `--dart-define=GHOST_STORE=appstore` (tool/build-ios-store.sh). Everything else the app is stays as it
/// was: Android, the computers, the browser and an iPhone built without it (TestFlight from a developer's own Mac, the
/// Simulator) are unchanged. What the flag takes out, and why, is listed in docs/app-store.md, one line per thing, with
/// the App Review guideline it would fail; every place that asks names [StoreBuild.on].
///
/// A constant where it comes from, so a release build leaves out what it gates: App Review reads a feature that is
/// there but switched off as a hidden one (guideline 2.3.1), so nothing it takes out may be reachable by any switch,
/// developer mode included.
library;

import 'package:flutter/foundation.dart' show visibleForTesting;

/// Whether this is the App Store build, as it was built.
const bool appStoreBuild = String.fromEnvironment('GHOST_STORE') == 'appstore';

abstract final class StoreBuild {
  /// Whether this is the App Store build: [appStoreBuild], or what a test said ([testAs]). Nothing in the app sets it,
  /// so a release build knows it as the constant and leaves out what it gates.
  static bool get on => _on ?? appStoreBuild;
  static bool? _on;

  /// A test drawn as the App Store build (true), as every other build (false), or as it was built (null).
  @visibleForTesting
  static void testAs(bool? on) => _on = on;

  /// Whether the App Store build leaves out the Settings section [id] (lib/ui/settings_panes.dart).
  static bool leavesOutSection(String id) => on && sectionsLeftOut.containsKey(id);

  /// Whether the App Store build leaves out the built-in plugin [id] (lib/plugins/registry.dart, `shippedPlugins`).
  static bool leavesOutPlugin(String id) => on && (pluginsLeftOut.containsKey(id) || id.startsWith(networkPluginPrefix));

  /// The other networks' plugins (lib/plugins/networks.dart: `net` and the network's id), all left out: see
  /// lib/inbox/inbox.dart, where the networks themselves are.
  static const networkPluginPrefix = 'net';

  /// The Settings sections the App Store build has none of, each with why.
  static const sectionsLeftOut = {
    'android': 'Android\'s own: the default SMS app. An iPhone has no texts for an app, and App Review turns down an app that names another phone platform (2.3.10).',
    'keyboard': 'Ghost Keyboard is an Android keyboard (2.3.10).',
    'texts': 'Texts are Android\'s; already hidden on an iPhone (Sms.standalone).',
    'updates': 'The app downloading and installing new versions of itself: the App Store updates an App Store app (2.5.2, 2.4.5).',
    'developer': 'Developer mode is a hidden feature (2.3.1); never on in this build (AppState.flag).',
    'api': 'The app\'s API, served from the phone and through the relay, for scripts to drive the app: developer mode\'s (2.3.1, 2.5.2).',
    'admin': 'Stardust and badges given out, for the admin in developer mode (2.3.1).',
    'connections': 'The other networks\' sign-ins (lib/ui/inbox_ui.dart): this build has none of them.',
    'encryption': 'Encrypted texts, which are Android\'s: everything this build sends is sealed already.',
  };

  /// The built-in plugins the App Store build has none of, each with why.
  static const pluginsLeftOut = {
    'wallet': 'Crypto: ETH and USDC sent from a connected wallet. App Review takes wallets only from an organisation\'s account, and looks hard at crypto in chats (3.1.5).',
    'spotify': 'Spotify DJ: the Spotify app\'s sound captured and played to everyone in a call, which Spotify\'s terms forbid (5.2.3).',
    'claude': 'Claude answering in a circle: members\' messages go to an outside AI, which App Review asks to be disclosed and agreed to by each of them first (5.1.2(i)).',
    'notion': 'Notion link cards and Claude\'s Notion tools: a token shared with every member of a circle; left out with Claude.',
    'humancheck': 'Human check: a challenge sent from the person\'s account on another network, which this build has none of.',
    'voicechanger': 'Voice changer: your recordings sent to ElevenLabs, an outside AI (5.1.2(i)).',
    // Texts' own, with nothing to work on in a build with no texts and no other networks: listed, they would be
    // features that do nothing (2.1, 4.2).
    'codes': 'Codes: sign-in codes read from texts.',
    'kinds': 'Kinds: texts sorted into bills, deliveries, sales and the rest.',
    'spam': 'Spam: texts judged as spam.',
    'strangers': 'Strangers: a guess at a number not in your contacts.',
    'cleaner': 'Cleaner: conversations of texts deleted in bulk, by kind.',
    'quiet': 'Quiet hours: texts from strangers, spam and sales silenced.',
  };
}
