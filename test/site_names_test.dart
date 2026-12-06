import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/circles/invite_word.dart';
import 'package:ghost_messaging/desktop/updates.dart';
import 'package:ghost_messaging/files/deal_link.dart';
import 'package:ghost_messaging/friends/add_link.dart';
import 'package:ghost_messaging/invites/invite_seal.dart';
import 'package:ghost_messaging/market/market_api.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/net/relay_choice.dart';
import 'package:ghost_messaging/site.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// Uplink's name moved from gogho.st to satellite.im (Matt, 2026-12-04: "we should migrate everything through our
/// satellite.im domain and depricate all gogho.st ones"): every link and address the app makes is satellite.im's, and
/// what was made under gogho.st before still opens, since builds from before keep making such links and the box keeps
/// answering for them (tool/deploy-site.mjs).
void main() {
  final seed = '7' * 64;
  final name = base64Url.encode(utf8.encode('Book Club')).replaceAll('=', '');

  test('Uplink\'s own names: satellite.im, and gogho.st and ghost-sms.com from before, with www or without', () {
    for (final h in ['satellite.im', 'www.satellite.im', 'Satellite.IM', 'gogho.st', 'www.gogho.st', 'ghost-sms.com', 'www.ghost-sms.com']) {
      expect(isSiteHost(h), isTrue, reason: h);
    }
    for (final h in ['', 'satellite.im.example.com', 'evilsatellite.im', 'gogho.st.example', 'relay.example.com', 'app.satellite.im']) {
      expect(isSiteHost(h), isFalse, reason: h);
    }
    expect(siteUrl, 'https://satellite.im');
    // The backend's name since 2026-12-05 is the same box's: its own and its sea. name, but not the other relays'.
    expect([isSiteHost('deepspaceshipping.co'), isSiteHost('sea.deepspaceshipping.co'), isSiteHost('fra.deepspaceshipping.co')], [true, true, false]);
    expect(backendUrl, 'https://deepspaceshipping.co');
  });

  test('the relay the app uses where none is chosen is deepspaceshipping.co\'s; one kept from before at satellite.im or gogho.st is the same', () {
    expect(Net.defaultHub, 'wss://deepspaceshipping.co/hub');
    expect(Net.isFormerDefaultHub('wss://satellite.im/hub'), isTrue);
    expect(Net.isFormerDefaultHub('wss://gogho.st/hub'), isTrue);
    expect(Net.isFormerDefaultHub('wss://ghost-sms.com/hub'), isTrue);
    expect(Net.isFormerDefaultHub('wss://www.gogho.st/hub'), isTrue);
    for (final u in ['wss://deepspaceshipping.co/hub', 'wss://relay.example.com/hub', 'wss://gogho.st:8443/hub', 'ws://gogho.st/hub', 'wss://gogho.st/other', '']) {
      expect(Net.isFormerDefaultHub(u), isFalse, reason: u);
    }
    for (final u in ['wss://deepspaceshipping.co/hub', 'wss://satellite.im/hub', 'wss://gogho.st/hub', 'wss://ghost-sms.com/hub']) {
      expect(isOwnRelay(u), isTrue, reason: u);
      expect(marketIsOwn(u), isTrue, reason: u);
      expect(relayHostForLinks(u), isNull, reason: 'a link names no relay for Uplink\'s own ($u)');
    }
    expect(isOwnRelay('wss://relay.example.com/hub'), isFalse);
    expect(relayInUseWords(Net.defaultHub), 'Uplink\'s relay (satellite.im)');
    expect(relayInUseWords('wss://gogho.st/hub'), 'Uplink\'s relay (gogho.st)');
    // A v2 sign-in names the host dialled: the relay must have deepspaceshipping.co among its names (GHOST_HUB_NAMES).
    expect(HubCarrier.hostOf(Net.defaultHub), 'deepspaceshipping.co');
  });

  test('the links the app makes are satellite.im\'s', () {
    final circle = Circle.fromLink('https://gogho.st/join/#c.$seed.$name')!;
    expect(circle.link, 'https://satellite.im/join/#c.$seed.$name');
    final space = VoiceChannel.fromLink('https://gogho.st/join/#$seed.$name.text')!;
    expect(space.link, startsWith('https://satellite.im/join/#$seed.'));
    final owner = NetKeys.generate();
    final blend = BlendInvite(seed: seed, secret: '8' * 64, hostOwner: NetCrypto.hex(owner.public), hostName: 'Night Owls', hostHue: 'purple', name: 'Lounge', kind: SpaceKind.text);
    expect(blend.link, startsWith('https://satellite.im/join/#b.'));
    expect(addMeLink('maya'), 'https://satellite.im/add/maya');
    expect(addMeLink('maya', id: 'a' * 32), 'https://satellite.im/add/maya#${'a' * 32}');
    expect(inviteWordLink('bookclub'), 'https://satellite.im/c/bookclub');
    expect(dealUrl('a' * 32, List.filled(32, 1), ''), startsWith('https://satellite.im/d/#${'a' * 32}.'));
    // Updates come from the backend's name (the same box, which still answers them under satellite.im for builds from before).
    expect([macFeed, windowsFeed, linuxFeed], ['https://deepspaceshipping.co/mac.json', 'https://deepspaceshipping.co/windows.json', 'https://deepspaceshipping.co/linux.json']);
  });

  test('links made under gogho.st, and the same under satellite.im, still open', () {
    for (final host in ['satellite.im', 'gogho.st']) {
      final circleLink = 'https://$host/join/#c.$seed.$name';
      expect(Circles.linkIn('Join us: $circleLink tonight'), circleLink, reason: host);
      final owner = NetKeys.generate();
      final blend = BlendInvite(seed: seed, secret: '8' * 64, hostOwner: NetCrypto.hex(owner.public), hostName: 'Night Owls', hostHue: 'purple', name: 'Lounge', kind: SpaceKind.text);
      final blendLink = blend.link.replaceFirst('https://satellite.im/', 'https://$host/');
      expect(BlendInvite.linkIn('see $blendLink.'), blendLink, reason: host);
      expect(BlendInvite.parse(blendLink)?.seed, seed, reason: host);
      expect(addLinkUsername('https://$host/add/maya#${'a' * 32}'), 'maya', reason: host);
      expect(addLinkUsername('https://www.$host/add/@maya'), 'maya', reason: host);
      expect(inviteWordIn('Join us: https://$host/c/bookclub tonight'), 'bookclub', reason: host);
      expect(tidyInviteWord('https://$host/c/BookClub'), 'bookclub', reason: host);
      expect(WaitingInvite.fromJson({'v': 1, 'k': 'circle', 'l': circleLink, 'n': 'Book club', 'by': 'Matt'})?.link, circleLink, reason: host);
      expect(dealHost(Uri.parse('https://$host/share')), '', reason: host);
    }
    // Anywhere else is no link of the app's.
    expect(Circles.linkIn('https://example.com/join/#c.$seed.$name'), isNull);
    expect(addLinkUsername('https://example.com/add/maya'), isNull);
    expect(inviteWordIn('https://example.com/c/bookclub'), isNull);
    expect(WaitingInvite.fromJson({'v': 1, 'k': 'circle', 'l': 'https://example.com/join/#c.$seed', 'n': 'x', 'by': 'y'}), isNull);
    expect(WaitingInvite.fromJson({'v': 1, 'k': 'circle', 'l': 'https://ghost-sms.com/join/#c.$seed', 'n': 'x', 'by': 'y'}), isNull, reason: 'never read before, and not now');
    expect(dealHost(Uri.parse('https://relay.example.com/share')), 'relay.example.com');
    expect(reservedInviteWords, contains('satellite'));
  });

  test('the phone app: satellite.im\'s relay and updates, and its links under both names open the app', () {
    const kt = 'android/app/src/main/kotlin/com/infamousvague/ghostmessaging';
    expect(File('$kt/HubPeek.kt').readAsStringSync(), contains('const val DEFAULT_HUB = "${Net.defaultHub}"'));
    expect(File('$kt/Updater.kt').readAsStringSync(), contains('const val BASE = "$backendUrl"'));
    final main = File('$kt/MainActivity.kt').readAsStringSync();
    expect(main, contains('host == "satellite.im" || host == "gogho.st"'));
    expect(main, isNot(contains('link.host == "gogho.st"')), reason: 'each link checks both names, through ownHost');
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final host in ['satellite.im', 'gogho.st']) {
      for (final path in ['/join', '/c/', '/add/']) {
        expect(manifest, contains('<data android:scheme="https" android:host="$host" android:pathPrefix="$path" />'), reason: '$host$path');
      }
    }
  });

  test('the box: satellite.im has the whole block, gogho.st keeps what copies and links from before need', () {
    final deploy = File('tool/deploy-site.mjs').readAsStringSync();
    expect(deploy, contains("const DOMAIN = 'satellite.im';"));
    expect(deploy, contains("const FORMER = 'gogho.st';"));
    final at = deploy.indexOf('\${FORMER} {'), end = deploy.indexOf('\nwww.\${FORMER} {');
    expect(at, greaterThan(0));
    final former = deploy.substring(at, end);
    for (final kept in ['@release path \${RELEASED}', '@relay path /hub /hop /relay/* /link/* /word/*', '/usage /chain', '@discord path', '@assetlinks path /.well-known/assetlinks.json', 'path /app/clear-site-data']) {
      expect(former, contains(kept), reason: kept);
    }
    expect(former, contains('redir https://\${DOMAIN}{uri} permanent'));
  });
}
