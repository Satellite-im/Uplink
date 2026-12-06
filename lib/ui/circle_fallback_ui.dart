/// What the app says of falling back to a circle's relays (lib/net/circle_fallback.dart; docs/CIRCLE_RELAYS.md,
/// section 6): asking first before a circle's only relay up is reached straight from this device, the words on the
/// title bar's pill, and what doesn't work meanwhile.
library;

import 'package:flutter/widgets.dart';

import '../art/lucide.g.dart';
import '../l10n/words.dart';
import '../net/circle_fallback.dart';
import 'common.dart';

/// "On Book club's relays": the pill's words, and Settings › Routes › Relay server's, while on a circle's relays.
String onCircleRelaysWords(OnCircleRelays on) => 'On {circle}\'s relays'.tf({'circle': on.circleName});

/// What doesn't work while on a circle's relays, in the language drawn now.
String circleRelaysLimits() =>
    'Uplink\'s relays can\'t be reached, so your circle\'s relays carry your circle chats, their history, and messages and files between members. Until Uplink\'s relays answer again, these don\'t work: people you share no circle with a relay up, signing up, usernames, notifications, and calls that need a relay to get through.'.t;

/// Asked before reaching a circle's only relay up straight from this device, so its keeper sees this device's address:
/// yes only where the person says so.
Future<bool> askCircleRelayDirect(BuildContext context, String hostName) async {
  var yes = false;
  await showChoices(
    context,
    title: '{host}\'s relay will see your IP address. Go on?'.tf({'host': hostName}),
    choices: [Choice('Go on', Lucide.check, () => yes = true, hint: 'This circle has no second relay to hide it.')],
  );
  return yes;
}
