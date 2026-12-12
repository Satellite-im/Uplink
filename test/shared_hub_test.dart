// Uplink's relays work as one network (Matt, 2026-12-06: "circles and everything like files and whatnot should all work
// as if it's one network"): files, circle pictures and souls go to the box from any of them, links name no relay for
// any of them, and sign-in says nothing about which of them is in use.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/files/deal_link.dart' show dealBase;
import 'package:ghost_messaging/files/files_api.dart';
import 'package:ghost_messaging/files/files_store.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/net/relay_choice.dart';
import 'package:ghost_messaging/souls/souls_send.dart';
import 'package:ghost_messaging/stardust/stardust_bridge_api.dart';
import 'package:ghost_messaging/ui/account_screens.dart' show noAccountWords, signInRelayWords;
import 'package:ghost_messaging/ui/feedback_screen.dart' show feedbackGoesWords;
import 'package:ghost_messaging/voice/voice.dart' show HubVoiceRoute;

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

  // A page in a browser may speak only to its own relay at the address it came from (its policy's connect-src): the page
  // at satellite.im/app/ is on the box by that name, and the box at deepspaceshipping.co is another address it can't
  // reach (test/live/files_live_test.dart found its Files sent there).
  test('in a browser, Files, deal links, souls, Stardust and feedback go to the page\'s own relay; on a phone or computer, to the box', () {
    final homeWas = Net.homeHub;
    addTearDown(() {
      sharedHubAsPage = null;
      Net.homeHub = homeWas;
    });
    const page = 'wss://satellite.im/hub';
    final ewr = officialRelayByCode('ewr')!.hub;
    HubVoiceRoute route(String hub) => HubVoiceRoute(HubCarrier(url: hub, signer: KeysSigner(NetKeys.generate())));
    for (final (web, at, want) in [(true, page, page), (false, page, Net.defaultHub), (false, ewr, Net.defaultHub), (true, 'wss://relay.example.com/hub', 'wss://relay.example.com/hub')]) {
      sharedHubAsPage = web;
      Net.homeHub = at;
      final why = '${web ? 'a page' : 'an app'} on $at';
      expect(sharedHubHere(at), want, reason: why);
      expect(FilesStore.baseOn(route(at)), FilesApi.baseFor(want), reason: why);
      expect(dealBase(FilesStore.baseOn(route(at))!), dealBase(FilesApi.baseFor(want)), reason: why);
      expect(SoulsApi.live().hubUrl, want, reason: why);
      expect(StardustBridgeApi.live().hubUrl, want, reason: why);
    }
    expect(FilesStore.baseOn(null), isNull);
    sharedHubAsPage = true;
    expect(FilesStore.baseOn(route(page)).toString(), 'https://satellite.im/files');
    // Feedback from a page: sendFeedbackLive asks sharedHubHere, as above.
    expect(File('lib/ui/feedback_screen.dart').readAsStringSync(), contains('sendFeedbackOrOurs(hubUrl: sharedHubHere(inUse),'));
  });

  // A doc link names what its file can see: [sharedHubFor] in a file that imports sharedHubHere alone links nothing,
  // and said the box where a page in a browser asks its own relay (lib/stardust/stardust_bridge_api.dart, found with the
  // live suite, 2026-12-11; Matt: "start on … anything else you found").
  test('a file\'s docs link the shared relay it uses, by a name it imports', () {
    final import = RegExp(r"import '[^']*net/official_relays\.dart'(?:\s+show\s+([\w\s,]+))?;|import 'official_relays\.dart'(?:\s+show\s+([\w\s,]+))?;");
    var linked = 0;
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      if (f.path.endsWith('net/official_relays.dart')) continue;
      final text = f.readAsStringSync();
      final m = import.firstMatch(text);
      // Everything, where it is imported whole; nothing, where it isn't imported.
      final shown = m == null ? <String>{} : (m.group(1) ?? m.group(2))?.split(',').map((x) => x.trim()).toSet();
      for (final name in ['sharedHubFor', 'sharedHubHere', 'sharedHubAsPage']) {
        if (!text.contains('[$name]')) continue;
        linked++;
        expect(shown == null || shown.contains(name), isTrue, reason: '${f.path} links [$name], which it doesn\'t import');
      }
    }
    expect(linked, greaterThanOrEqualTo(3));
  });
}
