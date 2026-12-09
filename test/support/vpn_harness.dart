import 'dart:convert';
import 'dart:typed_data';

import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/vpn/vpn.dart';

/// The authority (`/vpn`) and its nodes (`/node-<code>`) as relay/lib/vpn_authority.dart and vpn_node.dart answer.
class FakeAuthority {
  static const gb = 1000 * 1000 * 1000;
  static final serverKey = base64Encode(List.filled(32, 7));

  final List<Map<String, Object?>> nodes = [
    {'code': 'ewr', 'city': 'New Jersey', 'endpoint': '203.0.113.4:51820', 'server': serverKey, 'api': 'https://ewr.test/node-ewr', 'full': false},
    {'code': 'lhr', 'city': 'London', 'endpoint': '203.0.113.5:51820', 'server': serverKey, 'api': 'https://lhr.test/node-lhr', 'full': false},
  ];

  final asked = <String>[];
  var badSignatures = 0;
  String nonce = '';
  Map<String, Object?>? leaseAsked;
  Map<String, Object?>? signedLease;
  String leaseId = '';
  final joined = <Object?>[];
  final ended = <String>[];
  String? leaseRefusal;
  int used = 0;

  /// Stardust: what the account has, the buyings by their names, and answers to lose on the way (a buying that
  /// went through and whose answer never came back).
  int stardust = 1000;
  int extra = 0;
  final buys = <String, int>{};
  int loseBuyAnswers = 0;

  /// The wallet's live lease as the authority has it, where another device took it; the last one made otherwise.
  String? liveLease;

  /// The wallet bound to the account by its first signature: later leases for it need none.
  String? bound;

  Map<String, Object?> _usage() => {'wallet': ?bound, 'used': used, 'free': 5 * gb, 'extra': extra, 'limit': 5 * gb + extra, 'resetsAt': DateTime.utc(2027).millisecondsSinceEpoch, 'mbit': 20, 'lease': ?(liveLease ?? (leaseId.isEmpty ? null : leaseId))};

  Future<({int status, Map<String, String> headers, Uint8List body})> transport(String method, Uri url, Map<String, String> headers, List<int> body, {required int most}) async {
    asked.add('$method ${url.path}');
    ({int status, Map<String, String> headers, Uint8List body}) say(Map<String, Object?> j, [int status = 200]) => (status: status, headers: const {}, body: Uint8List.fromList(utf8.encode(jsonEncode(j))));
    if (url.path.startsWith('/node-')) {
      joined.add(jsonDecode(utf8.decode(body)));
      return say({'ok': true, 'address': '10.64.4.2/32', 'dns': '10.64.0.1', 'server': serverKey, 'endpoint': url.path.contains('ewr') ? '203.0.113.4:51820' : '203.0.113.5:51820', 'allowed': '0.0.0.0/0, ::/0', 'until': 0});
    }
    if (url.path == '/vpn/nodes') return say({'ok': true, 'nodes': nodes, 'free': 5 * gb, 'mbit': 20, 'stardustPerGb': 200, 'packs': [1, 5, 20]});
    final key = base64Decode(headers['x-ghost-key']!), sig = base64Decode(headers['x-ghost-sig']!), time = int.parse(headers['x-ghost-time']!);
    if (!NetCrypto.verify(key, utf8.encode(vpnAppWords(url.path, time, NetCrypto.hex(NetCrypto.sha256(body)))), sig)) {
      badSignatures++;
      return say({'ok': false, 'error': 'bad_signature'}, 401);
    }
    final j = (jsonDecode(utf8.decode(body)) as Map).cast<String, Object?>();
    switch (url.path) {
      case '/vpn/challenge':
        nonce = '${asked.length}'.padLeft(32, '0');
        return say({'ok': true, 'nonce': nonce, 'id': NetCrypto.idOf(key)});
      case '/vpn/lease':
        leaseAsked = j;
        if (leaseRefusal != null) return say({'ok': false, 'error': leaseRefusal, 'message': 'server words'}, 403);
        if (j['walletSig'] == null && bound != j['wallet']) return say({'ok': false, 'error': 'wallet_sign'}, 401);
        bound = j['wallet'] as String;
        leaseId = '${asked.length}'.padLeft(32, 'a');
        signedLease = {
          'lease': {'v': 1, 'id': leaseId, 'wallet': j['wallet'], 'device': j['device'], 'node': j['node'], 'ip': '10.64.4.2', 'bytes': 5 * gb, 'mbit': 20, 'until': DateTime.now().add(const Duration(hours: 24)).millisecondsSinceEpoch},
          'sig': base64Encode(List.filled(64, 1)),
        };
        return say({'ok': true, 'lease': signedLease, 'node': nodes.first, 'usage': _usage()});
      case '/vpn/usage':
        return say({'ok': true, 'usage': _usage()});
      case '/vpn/buy':
        final id = j['id'] as String, n = j['gb'] as int;
        if (buys.containsKey(id)) return say({'ok': true, 'again': true, 'usage': _usage()});
        if (leaseId.isEmpty) return say({'ok': false, 'error': 'no_wallet', 'message': 'server words'}, 403);
        if (![1, 5, 20].contains(n)) return say({'ok': false, 'error': 'pack'}, 400);
        if (stardust < n * 200) return say({'ok': false, 'error': 'not_enough'}, 402);
        stardust -= n * 200;
        extra += n * gb;
        buys[id] = n;
        if (loseBuyAnswers > 0) {
          loseBuyAnswers--;
          throw Exception('the answer was lost');
        }
        return say({'ok': true, 'usage': _usage(), 'stardust': stardust});
      case '/vpn/end':
        ended.add(j['lease'] as String);
        return say({'ok': true, 'usage': _usage()});
    }
    return say({'ok': false, 'error': 'not_found'}, 404);
  }
}
