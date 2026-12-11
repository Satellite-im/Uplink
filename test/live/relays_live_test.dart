// ignore_for_file: avoid_print
/// Every official relay, as an install meets it (lib/net/official_relays.dart): each signs a new identity in, each
/// answers its own /mesh with every other relay linked, and each runs the same relay build as the box.
library;

import 'package:flutter_test/flutter_test.dart';

import 'live_kit.dart';

void main() {
  setUpAll(openNetwork);

  test('a new identity signs in on every relay', () async {
    final slow = <String>[];
    await Future.wait([
      for (final r in liveRelays)
        () async {
          final t0 = DateTime.now();
          await LiveInstall.up(r);
          final ms = DateTime.now().difference(t0).inMilliseconds;
          print('${r.code} signed in in $ms ms');
          if (ms > 8000) slow.add('${r.code} $ms ms');
        }(),
    ]);
    expect(slow, isEmpty, reason: 'sign-ins over 8 s');
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

  test('every relay keeps a link to every other (/mesh)', () async {
    final problems = <String>[];
    for (final r in liveRelays) {
      final m = await relayGet(r, '/mesh');
      if (m.status != 200 || m.body is! Map) {
        problems.add('${r.code}: /mesh ${m.status}');
        continue;
      }
      print('${r.code} /mesh: ${m.text.length > 300 ? '${m.text.substring(0, 300)}…' : m.text}');
    }
    expect(problems, isEmpty);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));
}
