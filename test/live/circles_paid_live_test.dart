// ignore_for_file: avoid_print
/// A paid circle on Uplink's real relays, as far as it goes without writing to the chain (test/live/circles_live_kit.dart;
/// CirclePass itself is another test's): terms signed by the owner and said in the manifest, then a new key handed only
/// to who may read it (lib/circles/circles.dart paidMay): the owner, whoever the owner lets in free, and anyone whose
/// time the chain says is paid for. Nothing is bought, so the chain is only read (accessUntil for a tag nobody paid on).
///
///     UPLINK_LIVE=1 flutter test test/live/circles_paid_live_test.dart
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/paid_circle.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/wallet/chains.dart';

import 'circles_live_kit.dart';
import 'live_kit.dart';

void main() {
  setUpAll(openNetwork);

  test('a circle made paid: its new key goes to whoever the owner lets in free, and not to a member who hasn\'t paid', () async {
    final [owner, maya, sam] = await Person.all([('ams', 'Owner'), ('yto', 'Maya'), ('sgp', 'Sam')]);
    final c = (await owner.circles.make(name: fresh('e2e paid circle')))!;
    await owner.inRoom(c);
    maya.acceptInvite(owner.held(c), by: 'Owner');
    sam.acceptInvite(owner.held(c), by: 'Owner');
    await maya.inRoom(c);
    await sam.inRoom(c);
    await until(() => owner.circles.roomOf(c)!.inboxes.length >= 2, () => 'inboxes ${owner.circles.roomOf(c)!.inboxes.keys}', within: across);
    final o = await owner.chat(c), m = await maya.chat(c), s = await sam.chat(c);

    // Terms on the CirclePass this build pays through, for a tag nobody has paid on: nothing written to the chain.
    final r = Random.secure();
    final pay = CirclePay(
      // Checksummed, as a wallet's address is shown and kept (EthAddress.checksummed): the terms are signed as written.
      owner: EthAddress.checksummed('0x${NetCrypto.hex(List.generate(20, (_) => r.nextInt(256)))}'),
      tag: '0x${NetCrypto.hex(List.generate(32, (_) => r.nextInt(256)))}',
      chain: OwnChain.chain.id,
      contract: OwnChain.circlePass!,
      price: BigInt.one,
      periodDays: 30,
      postPrice: BigInt.zero,
    );
    expect(await owner.circles.setComped(owner.held(c), maya.id), isTrue);
    expect(await maya.circles.setPay(maya.held(c), pay), isFalse, reason: 'the owner alone sets the terms');
    expect(await owner.circles.setPay(owner.held(c), pay), isTrue);
    expect(owner.held(c).manifest.pay, isNotNull, reason: 'the terms are the owner\'s, on the CirclePass here');
    expect(owner.epoch(c), 1, reason: 'newly sold: a new key');
    await until(() => sam.held(c).manifest.pay != null && maya.held(c).manifest.pay != null, () => 'the terms didn\'t reach them', within: across);

    await took('Maya, let in free, is handed the key', () => until(() => maya.epoch(c) == 1, () => 'Maya holds ${maya.epoch(c)}', within: across));
    // Sam asks too (his chat can't open what comes): he isn't handed it.
    final atSam = sam.count(s.hubRoom, owner.id);
    expect(o.send('for those who may read'), isTrue);
    await heard(m, 'for those who may read');
    await until(() => atSam.n >= 1, () => 'nothing reached Sam\'s device', within: across);
    await grace(const Duration(seconds: 5));
    expect(sam.epoch(c), 0);
    expect(words(s), isNot(contains('for those who may read')));
    expect(owner.circles.paidMay(owner.held(c).manifest, sam.id), isFalse);
    expect(owner.circles.paidMay(owner.held(c).manifest, maya.id), isTrue);
  }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));
}
