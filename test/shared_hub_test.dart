// Uplink's relays work as one network (Matt, 2026-12-06: "circles and everything like files and whatnot should all work
// as if it's one network"): files, circle pictures and souls go to the box from any of them, links name no relay for
// any of them, and sign-in says nothing about which of them is in use.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/files/files_api.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/net/relay_choice.dart';
import 'package:ghost_messaging/ui/account_screens.dart' show noAccountWords, signInRelayWords;
import 'package:ghost_messaging/ui/feedback_screen.dart' show feedbackGoesWords;

void main() {
  test('every official relay sends what is kept for everyone to the box', () {
    for (final r in officialRelays) {
      expect(sharedHubFor(r.hub), Net.defaultHub, reason: r.code);
      expect(FilesApi.baseFor(sharedHubFor(r.hub)), FilesApi.baseFor(Net.defaultHub), reason: r.code);
    }
    expect(sharedHubFor('wss://relay.example.com/hub'), 'wss://relay.example.com/hub', reason: 'a relay of someone\'s own keeps its own');
  });

  test('links and sign-in treat every official relay as Uplink\'s', () {
    for (final r in officialRelays) {
      expect(relayHostForLinks(r.hub), isNull, reason: r.code);
      expect(signInRelayWords(r.hub), isNull, reason: r.code);
      expect(noAccountWords(r.hub), 'No account has that username.', reason: r.code);
      expect(feedbackGoesWords(r.hub), 'It goes to the Uplink team.', reason: r.code);
    }
    expect(relayHostForLinks('wss://relay.example.com/hub'), 'relay.example.com');
    expect(signInRelayWords('wss://relay.example.com/hub'), isNotNull);
  });
}
