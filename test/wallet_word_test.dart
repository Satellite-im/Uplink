import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/friends/wallet_word.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/packet.dart';

import 'support/vouch_world.dart';

/// A friend's signed word for which wallet is theirs (lib/friends/wallet_word.dart; the contracts' audit of 2026-12-11,
/// L7): told sealed, held to the key held for them, the newest standing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const chain = 10143;
  const first = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8', second = '0x2B5AD5c4795c026514f8317c7a215E218DcCD6cF';
  Future<void> turn() => Future<void>.delayed(const Duration(milliseconds: 20));

  test('friends are told, sealed and once, and know it for theirs', () async {
    final w = VouchWorld(), maya = VouchPort(w, 'maya'), matt = VouchPort(w, 'matt');
    final all = await makeFriends([(maya, matt)]);
    expect(all[matt]!.walletOf(maya.keys.id, chain: chain), isNull);
    await all[maya]!.sayWallet(chain, first.toLowerCase());
    await all[maya]!.sayWallet(chain, first);
    await turn();
    expect(all[matt]!.walletOf(maya.keys.id, chain: chain), first);
    expect(all[matt]!.walletOf(maya.keys.id, chain: 143), isNull, reason: 'another chain\'s');
    expect(maya.sent.where((s) => s.envelope.body['s'] == 'sw'), hasLength(1));
    expect(maya.sent.where((s) => !s.sealed && s.envelope.body.containsKey('sw')), isEmpty);
    // It is kept with them, and read back.
    final back = Buddy.fromJson(all[matt]!.byId(maya.keys.id)!.toJson())!;
    expect(back.wallet!.address, first);
  });

  test('a newer wallet takes its place; an older one sent again, or one another key signed, changes nothing', () async {
    final w = VouchWorld(), maya = VouchPort(w, 'maya'), matt = VouchPort(w, 'matt');
    final all = await makeFriends([(maya, matt)]);
    await all[maya]!.sayWallet(chain, first);
    await turn();
    final old = all[matt]!.byId(maya.keys.id)!.wallet!;
    await all[maya]!.sayWallet(chain, second);
    await turn();
    expect(all[matt]!.walletOf(maya.keys.id, chain: chain), second);
    maya.deliver(matt, Envelope(kind: 'buddy', body: {'s': 'sw', 'sw': old.toJson()}));
    final thief = NetKeys.generate();
    final later = DateTime.now().millisecondsSinceEpoch + 5000;
    final forged = await WalletWord.make(by: maya.keys.id, chain: chain, address: first, t: later, sign: (m) async => NetCrypto.sign(thief, m));
    maya.deliver(matt, Envelope(kind: 'buddy', body: {'s': 'sw', 'sw': forged.toJson()}));
    maya.deliver(matt, Envelope(kind: 'buddy', body: {'s': 'me', 'n': 'Maya', 'sw': forged.toJson()}));
    await turn();
    expect(all[matt]!.walletOf(maya.keys.id, chain: chain), second);
  });

  test('a word with its address changed, or held to another key, isn\'t theirs', () async {
    final keys = NetKeys.generate(), w = VouchWorld(), maya = VouchPort(w, 'maya', keys: keys);
    final word = await WalletWord.make(by: keys.id, chain: chain, address: first, t: 5, sign: (m) async => NetCrypto.sign(keys, m));
    expect(word.checks(by: keys.id, byKey: maya.key), isTrue);
    expect(WalletWord.fromJson({...word.toJson(), 'a': second})!.checks(by: keys.id, byKey: maya.key), isFalse);
    expect(word.checks(by: keys.id, byKey: VouchPort(w, 'x').key), isFalse);
    expect(WalletWord.fromJson({...word.toJson(), 'a': 'nowhere'}), isNull);
  });
}
