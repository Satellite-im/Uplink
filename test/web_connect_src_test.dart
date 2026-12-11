// The app in a browser (lib/web/app.dart) may speak only to the addresses its page's policy names (connect-src): the
// header app.satellite.im's block and satellite.im/app/ send (APP_CSP, tool/deploy-site.mjs; made by tool/lib/web_site.mjs
// sentBeside, held to web/index.html in test/web_build_test.dart). Here every address the app's own code asks from a
// page is held to that policy. Files went to the box's other name, deepspaceshipping.co, which the policy doesn't name
// (found live by test/live/files_live_test.dart).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/analytics/analytics.dart' show Analytics;
import 'package:ghost_messaging/feedback/feedback_api.dart' show feedbackUrlFor;
import 'package:ghost_messaging/files/deal_link.dart' show dealBase;
import 'package:ghost_messaging/files/files_store.dart';
import 'package:ghost_messaging/market/market_api.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/site.dart' show siteUrl;
import 'package:ghost_messaging/souls/souls_send.dart';
import 'package:ghost_messaging/ui/report_sheet.dart' show reportsGoFromHere;
import 'package:ghost_messaging/voice/voice.dart' show HubVoiceRoute;

/// The policy's connect-src, from APP_CSP in tool/deploy-site.mjs.
List<String> appConnectSrc() {
  final csp = RegExp(r'const APP_CSP = "([^"]+)";').firstMatch(File('tool/deploy-site.mjs').readAsStringSync())!.group(1)!;
  return RegExp(r'connect-src ([^;]*)').firstMatch(csp)!.group(1)!.trim().split(RegExp(r'\s+'));
}

/// Whether [sources] let a page at [page] connect to [url], as a browser reads a source list: 'self' is the page's own
/// scheme and host (and its ws/wss), a source whose path ends in / takes everything under it, any other path only
/// itself.
bool allows(List<String> sources, Uri url, Uri page) {
  for (final s in sources) {
    if (s == "'self'") {
      final scheme = url.scheme == page.scheme || (page.scheme == 'https' && url.scheme == 'wss') || (page.scheme == 'http' && url.scheme == 'ws');
      if (scheme && url.host == page.host && url.port == page.port) return true;
      continue;
    }
    final src = Uri.parse(s);
    if (src.scheme != url.scheme || src.host != url.host || src.port != url.port) continue;
    if (src.path.isEmpty || (src.path.endsWith('/') ? url.path.startsWith(src.path) : url.path == src.path)) return true;
  }
  return false;
}

void main() {
  /// The hub the app's build names (tool/lib/web_site.mjs APP_HUB, GHOST_WEB_HUB; the page at satellite.im/app/ has it
  /// too, hubFor's own address).
  final hub = RegExp(r"export const APP_HUB = '([^']+)';").firstMatch(File('tool/lib/web_site.mjs').readAsStringSync())!.group(1)!;

  /// Every address the app asks from a page on [hub] over HTTP or a WebSocket, by what asks it.
  Map<String, Uri> asked() {
    final route = HubVoiceRoute(HubCarrier(url: hub, signer: KeysSigner(NetKeys.generate())));
    final files = FilesStore.baseOn(route)!;
    final space = '0' * 32, blob = '1' * 32;
    final share = dealBase(files);
    final souls = SoulsApi.live().hubUrl;
    return {
      'the hub': Uri.parse(Net.instance.hubUrl),
      'a Files space\'s list': Uri.parse('$files/$space/list'),
      'a Files space\'s blob': Uri.parse('$files/$space/blobs/$blob'),
      'a deal link made or listed': share,
      'a deal link\'s views': Uri.parse('$share/$blob'),
      'feedback': feedbackUrlFor(sharedHubHere(Net.instance.hubUrl)),
      if (reportsGoFromHere(browser: true, hub: Net.instance.hubUrl)) 'a report to the review': marketUrlFor(MarketApi.live().hubUrl, const ['abuse']),
      'usage events': Analytics.usageUrl!,
      // relay_rewards.dart rewardsBase: siteUrl's in a browser (kIsWeb, which a test can't set), held below.
      'relay rewards': Uri.parse('$siteUrl/rewards'),
      'relay rewards\' claims': Uri.parse('$siteUrl/rewards/claim'),
      'souls sent to a friend': soulsUrlFor(souls, 'send'),
      'a souls receipt': soulsUrlFor(souls, 'receipt'),
      // Not here: Stardust's bridge (StardustBridgeApi), asked only with the built-in wallet, which a page hasn't
      // (stardustGuideHasWallet), and by Me.soulsFromBox only on another of Uplink's relays than the page's.
    };
  }

  late String homeWas;
  setUp(() {
    homeWas = Net.homeHub;
    Net.homeHub = hub; // lib/web/app.dart: Net.homeHub = hubFor(the page's address)
    sharedHubAsPage = true;
  });
  tearDown(() {
    sharedHubAsPage = null;
    Net.homeHub = homeWas;
  });

  test('the page at satellite.im/app/ may reach everything the app asks', () {
    expect(File('lib/net/relay_rewards.dart').readAsStringSync(), contains("Uri.parse('\${kIsWeb ? siteUrl : backendUrl}/rewards')"));
    final page = Uri.parse('$siteUrl/app/');
    final src = appConnectSrc();
    final blocked = {for (final e in asked().entries) if (!allows(src, e.value, page)) e.key: '${e.value}'};
    expect(blocked, isEmpty, reason: 'connect-src ${src.join(' ')}');
  });

  // The policy names what the page sends beside its hub, so the same build works at an address of its own
  // (app.satellite.im, tool/lib/web_site.mjs), where 'self' is not satellite.im.
  test('the policy names everything the app asks beside its own address, for the page at app.satellite.im', () {
    final page = Uri.parse('https://app.satellite.im/');
    final src = appConnectSrc();
    final blocked = {for (final e in asked().entries) if (!allows(src, e.value, page)) e.key: '${e.value}'};
    expect(blocked, isEmpty, reason: 'connect-src ${src.join(' ')}');
  });
}
