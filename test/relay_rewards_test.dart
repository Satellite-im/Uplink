import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/relay_rewards.dart';

/// Stardust for running a relay, as the app asks Uplink's relay for it (lib/net/relay_rewards.dart). A relay with
/// its rewards off has no /rewards: the address falls through to its plain page, which says 200 with no JSON, and is
/// read as not paying yet, never as "said 200".
void main() {
  RelayRewards answering(int status, String body) => RelayRewards(
        base: Uri.parse('https://gogho.st'),
        transport: (method, url, headers, sent, {required most}) async => (status: status, headers: const <String, String>{}, body: Uint8List.fromList(utf8.encode(body))),
      );
  Future<String> said(RelayRewards r) async {
    try {
      await r.list();
      return 'listed';
    } on RewardsError catch (e) {
      return '$e';
    }
  }

  test('a relay without rewards, by a 404 or by its plain page, doesn\'t pay yet', () async {
    expect(await said(answering(404, 'not found')), contains('doesn\'t pay for relays yet'));
    expect(await said(answering(200, 'Ghost Messaging relay')), contains('doesn\'t pay for relays yet'));
  });

  test('anything else is said as it came', () async {
    expect(await said(answering(502, '<html>Bad gateway</html>')), contains('said 502'));
    expect(await said(answering(429, '{"err":"Slow down."}')), contains('Slow down.'));
  });
}
