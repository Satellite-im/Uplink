import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/desktop/update_keys.dart';
import 'package:ghost_messaging/desktop/updates.dart';
import 'package:ghost_messaging/net/crypto.dart';

/// The release key's signature on Windows and Linux updates (lib/desktop/updates.dart UpdateSignature; the Stage 1
/// security baseline, 2026-12-01): what tool/release-windows.mjs and tool/release-linux.mjs sign is what the app
/// checks, and an update without it is never brought down.
void main() {
  // Made by tool/lib/update_sign.mjs (Node's own ECDSA) with a key made for this test and thrown away: the app reads
  // what the release scripts write.
  const nodeKey = '0318513ae46cb5c5194af09788e6ac9039e074adc060317cb3db6a3bd74b3abe73';
  const nodeSig = '76dfb0be98836b969774dfb2f4c776948a56bb818a84abf26d1a66500b803172b152614d5b8ed8c84cb78d0184b16fa7b45919c4564aa4d4f9cd6eefe33bd891';
  final feed = Uri.parse('https://gogho.st/linux.json');
  Map<String, Object?> described({String version = '0.12.95', int build = 512, String sha = 'D7', int bytes = 39082738, String? sig = nodeSig}) => {
        'version': version,
        'versionCode': build,
        'url': 'ghost-messaging-linux.deb',
        'bytes': bytes,
        'sha256': sha * 32,
        'sig': ?sig,
      };
  MacRelease release([Map<String, Object?>? d]) => MacRelease.parse(jsonEncode(d ?? described()), feed)!;

  test('what Node signs on the Mac is what the app believes, for that file and nothing else', () {
    expect(utf8.decode(UpdateSignature.statement(UpdateSignature.linuxDeb, release())), 'uplink-update v1\nlinux-deb\n0.12.95\n512\n${'d7' * 32}\n39082738\n');
    expect(release().signature, nodeSig);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(), keys: const [nodeKey]), isTrue);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(described(sig: nodeSig.toUpperCase())), keys: const [nodeKey]), isTrue);
    // Another file of the release, or another release: not vouched for.
    expect(UpdateSignature.holds(UpdateSignature.linuxTar, release(), keys: const [nodeKey]), isFalse);
    expect(UpdateSignature.holds(UpdateSignature.windows, release(), keys: const [nodeKey]), isFalse);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(described(sha: 'D8')), keys: const [nodeKey]), isFalse);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(described(bytes: 39082739)), keys: const [nodeKey]), isFalse);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(described(build: 513)), keys: const [nodeKey]), isFalse);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(described(version: '0.12.96')), keys: const [nodeKey]), isFalse);
    // No signature, one that isn't one, another key's, or no key to check it with.
    expect(release(described(sig: null)).signature, isNull);
    expect(release(described(sig: 'ab' * 63)).signature, isNull);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(described(sig: null)), keys: const [nodeKey]), isFalse);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(), keys: [NetCrypto.hex(NetKeys.generate().public)]), isFalse);
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(), keys: const []), isFalse);
    // Any of several keys (one being replaced by another).
    expect(UpdateSignature.holds(UpdateSignature.linuxDeb, release(), keys: [NetCrypto.hex(NetKeys.generate().public), nodeKey]), isTrue);
  });

  test('every key the app lists is a key', () {
    for (final key in updateKeys) {
      expect(key, matches(RegExp(r'^0[23][0-9a-f]{64}$')));
      expect(NetCrypto.curve.curve.decodePoint(NetCrypto.unhex(key)), isNotNull);
    }
  });

  group('through the updater', () {
    late HttpServer server;
    late Directory dir;
    late Map<String, Object?> said;
    final package = List<int>.generate(1100 * 1024, (i) => i % 239);
    var fetched = 0;
    final mine = NetKeys.generate();

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('ghost-update-sig');
      fetched = 0;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        if (r.uri.path == '/feed.json') {
          r.response.write(jsonEncode(said));
        } else if (r.uri.path.endsWith('.deb') || r.uri.path.endsWith('.exe')) {
          fetched++;
          r.response.add(package);
        } else {
          r.response.statusCode = 404;
        }
        await r.response.close();
      });
    });
    tearDown(() async {
      await server.close(force: true);
      dir.deleteSync(recursive: true);
    });

    Uri at() => Uri.parse('http://127.0.0.1:${server.port}/feed.json');
    final sha = () {
      final f = File('${Directory.systemTemp.path}/ghost-update-sig-${DateTime.now().microsecondsSinceEpoch}')..writeAsBytesSync(package);
      final s = (Process.runSync('shasum', ['-a', '256', f.path]).stdout as String).split(' ').first;
      f.deleteSync();
      return s;
    }();
    Map<String, Object?> feedFor(String url, {String? signedAs}) {
      final d = <String, Object?>{'version': '0.12.95', 'versionCode': 512, 'url': url, 'bytes': package.length, 'sha256': sha};
      if (signedAs != null) d['sig'] = NetCrypto.hex(NetCrypto.sign(mine, UpdateSignature.statement(signedAs, MacRelease.parse(jsonEncode(d), at())!)));
      return d;
    }

    LinuxUpdateHost deb() => LinuxUpdateHost(env: {'XDG_CACHE_HOME': '${dir.path}/cache'}, exe: '/opt/ghost-messaging/ghost-messaging', build: 511, pkexec: () => '/usr/bin/pkexec', asRoot: (_) async => 0, launch: (_) async {}, quit: () {});

    test('Windows: an unsigned installer is never brought down, and the site is pointed to', () async {
      said = feedFor('ghost-messaging-setup.exe');
      final host = WindowsUpdateHost(env: {'LOCALAPPDATA': dir.path}, exe: '${dir.path}\\Programs\\Ghost Messaging\\ghost_messaging.exe', build: 511, version: '0.12.94', launch: (_) async {}, quit: () {});
      final u = MacUpdates(feed: at(), host: host, every: const Duration(days: 1), keys: [NetCrypto.hex(mine.public)]);
      addTearDown(u.dispose);
      await u.startChecking();
      expect(u.phase, MacUpdatePhase.manual);
      expect(u.release!.version, '0.12.95');
      expect(u.problem, 'Its release isn\'t signed with Uplink\'s key, so download it from 127.0.0.1.');
      expect(fetched, 0);
    });

    test('Linux: a .deb signed with the release key is brought down and made ready; unsigned, or signed as the archive, it is not', () async {
      final keys = [NetCrypto.hex(mine.public)];
      for (final (signedAs, takes) in [(null, false), (UpdateSignature.linuxTar, false), (UpdateSignature.windows, false), (UpdateSignature.linuxDeb, true)]) {
        said = feedFor('ghost-messaging-linux.deb', signedAs: signedAs);
        final before = fetched;
        final u = MacUpdates(feed: at(), host: deb(), part: null, every: const Duration(days: 1), keys: keys);
        await u.startChecking();
        expect(u.phase, takes ? MacUpdatePhase.ready : MacUpdatePhase.manual, reason: 'signed as $signedAs');
        expect(fetched - before, takes ? 1 : 0, reason: 'signed as $signedAs');
        if (!takes) expect(u.installCommand, isNull, reason: 'no command for a package never brought down');
        u.dispose();
      }
    });

    test('with no key listed, no Windows or Linux copy updates itself', () async {
      said = feedFor('ghost-messaging-linux.deb', signedAs: UpdateSignature.linuxDeb);
      final u = MacUpdates(feed: at(), host: deb(), every: const Duration(days: 1), keys: const []);
      addTearDown(u.dispose);
      await u.startChecking();
      expect(u.phase, MacUpdatePhase.manual);
      expect(fetched, 0);
    });
  });
}
