import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account_crypto.dart';
import 'package:ghost_messaging/circles/paid_circle.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/stardust/stardust_chain.dart';
import 'package:ghost_messaging/ui/circles/circle_paid.dart' show payWords;

/// Paid circles (docs/paid_circles.md): terms as the manifest carries them, the CirclePass's call data, post receipts
/// held to the vector the contract's tests are (contracts/stardust/test/CirclePass.t.sol), and the checks every reader
/// makes of a post that costs.
void main() {
  final one = StardustUnits.one;
  // Key 1 and 2's addresses, as Ethereum's own tests use them.
  final aliceKey = Uint8List.fromList([...List.filled(31, 0), 1]);
  final otherKey = Uint8List.fromList([...List.filled(31, 0), 2]);
  final alice = AccountCrypto.addressOf(AccountCrypto.publicOf(aliceKey));
  Uint8List signA(Uint8List d) => AccountCrypto.signHash(aliceKey, d);
  Uint8List signB(Uint8List d) => AccountCrypto.signHash(otherKey, d);

  CirclePay pay({BigInt? price, int days = 0, BigInt? post}) => CirclePay(
    owner: '0x7E5F4552091A69125d5DfCb7b8C2659029395Bdf',
    tag: '0x${'01' * 32}',
    chain: 10143,
    contract: '0x5FbDB2315678afecb367f032d93F642f64180aa3',
    price: price ?? BigInt.zero,
    periodDays: days,
    postPrice: post ?? BigInt.zero,
  );

  test('a receipt\'s digest is the one the contract signs for', () {
    final total = one * BigInt.from(15) ~/ BigInt.from(10), member = Uint8List.fromList(List.filled(32, 2));
    final d = SpendReceipt.digestOf(pay(), member, 2, total, post: Uint8List.fromList(List.filled(32, 3)));
    expect('0x${NetCrypto.hex(d)}', '0xdf9c887865261c1316578b48e334ec255f721ae211ae050fa6c3e91c069935b3');
    // As the contracts deployed before receipts named their post have it (version "1", no post).
    final before = SpendReceipt.digestOf(pay(), member, 2, total);
    expect('0x${NetCrypto.hex(before)}', '0x5f090263a54e351a76cb6fa771174c3d93c124c9bd1dfee8d2c9959022204037');
  });

  // The contracts' audit of 2026-12-11, L8: the one deployed then is paid through until a new one is, as it was.
  test('for a contract from before, a receipt names no post, and collects as that contract takes it', () {
    final old = CirclePay.fromJson({...pay(post: one).toJson(), 'a': '0x0756914Af1A02F5bfaC391eAEDeCE4d1C57EFF05'})!;
    expect([old.namesPosts, pay().namesPosts], [false, true]);
    final r = SpendReceipt.sign(old, 'someone', 'm1', alice, 0, one, signA);
    expect([r.post, r.toJson().containsKey('p')], [null, false]);
    expect(r.signedFor(old, 'someone', 'm1'), isTrue);
    expect(r.signedFor(pay(post: one), 'someone', 'm1'), isFalse, reason: 'the new one wants the post named');
    final call = PassCalls.collectCall(old, 'someone', r);
    expect(call.length, 2 + 8 + (6 + 1 + 3) * 64);
    expect(call.substring(2, 10), NetCrypto.hex(PassCalls.collectBefore));
  });

  test('terms go round the manifest, and nonsense is no terms', () {
    final p = pay(price: one * BigInt.from(100), days: 30, post: one ~/ BigInt.from(10));
    expect(CirclePay.fromJson(p.toJson()), p);
    expect(CirclePay.fromJson({...p.toJson(), 'p': '-1'}), isNull);
    expect(CirclePay.fromJson({...p.toJson(), 'o': 'nobody'}), isNull);
    expect(CirclePay.fromJson('pay'), isNull);
    expect(p.sellsAccess && !p.forever && p.billsPosts, isTrue);
  });

  // Review M-3: only the owner's own terms, on the CirclePass this build knows, are acted on.
  test('terms are the owner\'s only where their identity signed them, and here only on the known contract', () async {
    final owner = KeysSigner(NetKeys.generate()), admin = KeysSigner(NetKeys.generate());
    final p = pay(price: one);
    final signed = p.signedWith(NetCrypto.hex(await owner.sign(p.signedText)));
    final ownerKey = NetCrypto.hex(owner.publicKey);
    expect(CirclePay.fromJson(signed.toJson())!.signedBy(ownerKey), isTrue);
    expect(p.signedBy(ownerKey), isFalse, reason: 'not signed');
    expect(p.signedWith(NetCrypto.hex(await admin.sign(p.signedText))).signedBy(ownerKey), isFalse, reason: 'an admin\'s');
    final moved = CirclePay.fromJson({...signed.toJson(), 'a': '0x${'99' * 20}'})!;
    expect(moved.signedBy(ownerKey), isFalse, reason: 'the payee\'s contract changed after signing');
    final was = OwnChain.circlePass;
    addTearDown(() => OwnChain.circlePass = was);
    OwnChain.circlePass = null;
    expect(p.here, isFalse, reason: 'no CirclePass in this build');
    OwnChain.circlePass = p.contract;
    expect(p.here, isTrue);
    expect(CirclePay.fromJson({...p.toJson(), 'a': '0x${'99' * 20}'})!.here, isFalse, reason: 'another contract');
  });

  test('a member on the chain is their id hashed with the tag, not their id', () {
    final m = memberOf(pay().tag, 'someone');
    expect(m.length, 32);
    expect(NetCrypto.hex(m), isNot(contains(NetCrypto.hex('someone'.codeUnits))));
    expect(memberOf('0x${'03' * 32}', 'someone'), isNot(m));
  });

  test('call data is the ABI\'s', () {
    final p = pay(price: one, days: 7);
    final buy = PassCalls.buyCall(p, 'someone', 2, one * BigInt.two);
    // A selector and six words, the fifth the period shown.
    expect(buy.length, 2 + 8 + 6 * 64);
    expect(buy.substring(2, 10), NetCrypto.hex(PassCalls.buy));
    expect(buy.substring(2 + 8 + 4 * 64, 2 + 8 + 5 * 64), 7.toRadixString(16).padLeft(64, '0'));
    final r = SpendReceipt.sign(pay(post: one), 'someone', 'm1', alice, 0, one, signA);
    final collect = PassCalls.collectCall(pay(post: one), 'someone', r);
    // Seven head words (the fourth the wallet, the sixth the post, the last the bytes' offset), the bytes' length, 65
    // bytes in three words.
    expect(collect.length, 2 + 8 + (7 + 1 + 3) * 64);
    expect(collect.substring(2 + 8 + 5 * 64, 2 + 8 + 6 * 64), NetCrypto.hex(SpendReceipt.postOf('m1')));
    expect(collect.substring(2 + 8 + 3 * 64 + 24, 2 + 8 + 4 * 64), alice.substring(2).toLowerCase());
    expect(collect.substring(2 + 8 + 6 * 64, 2 + 8 + 7 * 64), (7 * 32).toRadixString(16).padLeft(64, '0'));
    final account = PassAccount.fromWords([...List.filled(31, 0), 9, ...List.filled(31, 0), 4, ...List.filled(32, 0), ...List.filled(31, 0), 3])!;
    expect(account.deposited, BigInt.from(9));
    expect(account.collected, BigInt.from(4));
    expect(account.epoch, 3);
    expect(account.open, isTrue);
  });

  // Review L-1: a v the contract's ECDSA refuses is no receipt.
  test('a receipt goes round a post, and one with v 0 or 1 is none', () {
    final r = SpendReceipt.sign(pay(post: one), 'someone', 'm1', alice, 1, one, signA);
    final back = SpendReceipt.fromJson(r.toJson())!;
    expect(back.total, one);
    expect(back.epoch, 1);
    expect(back.wallet, alice);
    expect(back.signedFor(pay(post: one), 'someone', 'm1'), isTrue);
    final low = Uint8List.fromList(r.sig)..[64] = r.sig[64] - 27;
    expect(SpendReceipt.fromJson({...r.toJson(), 's': '0x${NetCrypto.hex(low)}'}), isNull);
  });

  group('access', () {
    test('read from what is held, forever and lapsed', () async {
      var now = 1767225600000;
      final access = PaidAccess(call: (_, _, _) async => List.filled(32, 0), clock: () => now);
      final p = pay(price: one, days: 7);
      expect(access.reads(pay(), 'free'), isTrue, reason: 'nothing sold: free to read');
      expect(access.reads(p, 'new'), isNull, reason: 'not asked yet');
      await Future<void>.delayed(Duration.zero);
      expect(access.reads(p, 'new'), isFalse, reason: 'the chain said never');
      access.hold(p, 'paid', until: now ~/ 1000 + 60);
      expect(access.reads(p, 'paid'), isTrue);
      now += 61000;
      expect(access.reads(p, 'paid'), isFalse, reason: 'ran out');
      access.hold(p, 'forever', until: -1);
      expect(access.reads(p, 'forever'), isTrue);
    });

    test('forever on the chain is forever here', () async {
      final access = PaidAccess(call: (_, _, _) async => List.filled(32, 0xff));
      expect(await access.until(pay(price: one), 'x'), -1);
    });
  });

  group('posts', () {
    final p = pay(post: one ~/ BigInt.from(10));
    final tenth = one ~/ BigInt.from(10);
    late PaidAccess access;
    late PaidPosts posts;
    PassAccount holds(BigInt deposited, {BigInt? collected, int leavingAt = 0, int epoch = 0}) =>
        PassAccount(deposited: deposited, collected: collected ?? BigInt.zero, leavingAt: leavingAt, epoch: epoch);
    setUp(() {
      access = PaidAccess(call: (_, _, _) async => throw StateError('not asked in these'));
      posts = PaidPosts(access: access);
      access.hold(p, 'alice', account: holds(one ~/ BigInt.from(4)), wallet: alice);
      access.hold(p, 'alice', terms: PassTerms(payee: alice, price: BigInt.zero, periodDays: 0, postPrice: tenth));
    });

    test('each post signs a higher total, until the balance runs out', () async {
      final a = posts.next(p, 'alice', 'm1', alice, signA)!, b = posts.next(p, 'alice', 'm2', alice, signA)!;
      expect(a.total, tenth);
      expect(b.total, tenth * BigInt.two);
      expect(posts.next(p, 'alice', 'm1', alice, signA), isNull, reason: '0.25 holds two posts at 0.1');
      expect(posts.mayPost(p, 'alice', alice), isFalse);
      final reader = PaidPosts(access: access);
      expect(await reader.pays(p, 'alice', 'm1', a), isTrue);
      expect(await reader.pays(p, 'alice', 'm2', b), isTrue);
      expect(reader.toCollect(p).single.r.total, tenth * BigInt.two, reason: 'the newest, for the payee');
    });

    // Review M-4: a post price raised in the manifest alone is never signed for.
    test('nothing is signed where the manifest\'s post price isn\'t the chain\'s', () {
      final dearer = pay(post: one ~/ BigInt.from(5));
      access.hold(dearer, 'alice', account: holds(one * BigInt.from(4)), wallet: alice);
      access.hold(dearer, 'alice', terms: PassTerms(payee: alice, price: BigInt.zero, periodDays: 0, postPrice: tenth));
      expect(posts.mayPost(dearer, 'alice', alice), isFalse);
      expect(posts.next(dearer, 'alice', 'm1', alice, signA), isNull);
    });

    test('a receipt pays for one post only', () async {
      final a = posts.next(p, 'alice', 'm1', alice, signA)!;
      expect(await posts.pays(p, 'alice', 'm1', a), isTrue);
      expect(await posts.pays(p, 'alice', 'm1', a), isTrue, reason: 'the same post again');
      expect(await posts.pays(p, 'alice', 'm2', a), isFalse, reason: 'copied onto another');
    });

    test('a receipt that isn\'t good pays for nothing', () async {
      final other = AccountCrypto.addressOf(AccountCrypto.publicOf(otherKey));
      expect(await posts.pays(p, 'alice', 'm', null), isFalse);
      expect(await posts.pays(p, 'alice', 'm', SpendReceipt.sign(p, 'alice', 'm', alice, 0, tenth, signB)), isFalse, reason: 'not the wallet it names');
      access.hold(p, 'alice', account: PassAccount.none, wallet: other);
      expect(await posts.pays(p, 'alice', 'm', SpendReceipt.sign(p, 'alice', 'm', other, 0, tenth, signB)), isFalse, reason: 'a wallet with nothing deposited');
      expect(await posts.pays(p, 'alice', 'm', SpendReceipt.sign(p, 'alice', 'm', alice, 0, tenth ~/ BigInt.two, signA)), isFalse, reason: 'not a whole post');
      expect(await posts.pays(p, 'alice', 'm', SpendReceipt.sign(p, 'alice', 'm', alice, 0, tenth * BigInt.from(3), signA)), isFalse, reason: 'above the deposit');
      expect(await posts.pays(p, 'alice', 'm', SpendReceipt.sign(p, 'alice', 'm', alice, 1, tenth, signA)), isFalse, reason: 'another epoch');
      expect(await posts.pays(p, 'bob', 'm', SpendReceipt.sign(p, 'alice', 'm', alice, 0, tenth, signA)), isFalse, reason: 'another member\'s');
      access.hold(p, 'alice', account: holds(one, leavingAt: 1), wallet: alice);
      expect(await posts.pays(p, 'alice', 'm', SpendReceipt.sign(p, 'alice', 'm', alice, 0, tenth, signA)), isFalse, reason: 'leaving');
    });

    // The contracts' audit of 2026-12-11, L8.
    test('a receipt copied onto another post is refused by a reader that never saw the first', () async {
      final a = posts.next(p, 'alice', 'm1', alice, signA)!;
      expect(await PaidPosts(access: access).pays(p, 'alice', 'm2', a), isFalse);
    });

    test('a total signed again for another post pays for nothing, after a restart too', () async {
      Map<String, Object?>? kept;
      posts.onSeen = (s) => kept = (jsonDecode(jsonEncode(s)) as Map).cast<String, Object?>();
      expect(await posts.pays(p, 'alice', 'm1', SpendReceipt.sign(p, 'alice', 'm1', alice, 0, tenth, signA)), isTrue);
      posts.keepSeenNow();
      final again = PaidPosts(access: access)..loadSeen(kept!);
      expect(await again.pays(p, 'alice', 'm2', SpendReceipt.sign(p, 'alice', 'm2', alice, 0, tenth, signA)), isFalse);
      expect(await again.pays(p, 'alice', 'm1', SpendReceipt.sign(p, 'alice', 'm1', alice, 0, tenth, signA)), isTrue, reason: 'the same post again');
      expect(await again.pays(p, 'alice', 'm3', SpendReceipt.sign(p, 'alice', 'm3', alice, 0, tenth + BigInt.one, signA)), isFalse, reason: 'a step shorter than the price');
      expect(await again.pays(p, 'alice', 'm3', SpendReceipt.sign(p, 'alice', 'm3', alice, 0, tenth * BigInt.two, signA)), isTrue);
    });

    test('posts are shown after the price changes, whatever the totals then are, and in any order', () async {
      final three = pay(post: one * BigInt.from(3)), two = pay(post: one * BigInt.two);
      for (final (q, price) in [(three, 3), (two, 2)]) {
        access.hold(q, 'alice', account: holds(one * BigInt.from(100)), wallet: alice);
        access.hold(q, 'alice', terms: PassTerms(payee: alice, price: BigInt.zero, periodDays: 0, postPrice: one * BigInt.from(price)));
        final r = posts.next(q, 'alice', 'm$price', alice, signA)!;
        expect(r.total, one * BigInt.from(price == 3 ? 3 : 5));
        expect(await posts.pays(q, 'alice', 'm$price', r), isTrue);
      }
      final a = posts.next(two, 'alice', 'a', alice, signA)!, b = posts.next(two, 'alice', 'b', alice, signA)!;
      expect(await posts.pays(two, 'alice', 'b', b), isTrue, reason: 'the later first');
      expect(await posts.pays(two, 'alice', 'a', a), isTrue);
    });

    test('a new epoch signs on from what was collected', () {
      access.hold(p, 'alice', account: holds(one, collected: tenth * BigInt.from(3), epoch: 2), wallet: alice);
      final r = posts.next(p, 'alice', 'm1', alice, signA)!;
      expect(r.epoch, 2);
      expect(r.total, tenth * BigInt.from(4));
    });

    test('where posts cost nothing, nothing is asked', () async {
      expect(await posts.pays(pay(), 'anyone', 'm', null), isTrue);
    });

    test('totals signed are kept across a restart, and learned from its own posts', () async {
      final kept = <String, String>{};
      posts.onSpent = kept.addAll;
      posts.next(p, 'alice', 'm1', alice, signA);
      final again = PaidPosts(access: access)..load(kept);
      expect(again.next(p, 'alice', 'm1', alice, signA)!.total, tenth * BigInt.two);
      final other = PaidPosts(access: access);
      await other.pays(p, 'alice', 'm', SpendReceipt.sign(p, 'alice', 'm', alice, 0, tenth, signA), me: 'alice');
      expect(other.next(p, 'alice', 'm1', alice, signA)!.total, tenth * BigInt.two);
    });

    test('receipts to collect are kept, and forgotten once collected', () async {
      Map<String, Object?>? kept;
      posts.onReceipts = (r) => kept = r;
      await posts.pays(p, 'alice', 'm', SpendReceipt.sign(p, 'alice', 'm', alice, 0, tenth, signA));
      final again = PaidPosts(access: access)..loadReceipts(kept!);
      expect(again.toCollect(p).single.id, 'alice');
      again.collected(p, 'alice', alice);
      expect(again.toCollect(p), isEmpty);
    });
  });

  test('taking a post balance back: open, a week\'s notice, then ready; nothing where nothing is left', () {
    final t = 1767225600;
    PassAccount a(int dep, int col, int leaving) => PassAccount(deposited: BigInt.from(dep), collected: BigInt.from(col), leavingAt: leaving, epoch: 0);
    expect(takeBackOf(a(5, 5, 0), t), isNull);
    expect(takeBackOf(a(0, 0, 0), t), isNull);
    final open = takeBackOf(a(5, 2, 0), t)!;
    expect((open.open, open.rest), (true, BigInt.from(3)));
    final waiting = takeBackOf(a(5, 2, t + 6 * 86400 + 5), t)!;
    expect((waiting.waiting, waiting.days), (true, 7));
    expect(takeBackOf(a(5, 2, t + 3600), t)!.days, 1);
    final ready = takeBackOf(a(5, 2, t), t)!;
    expect((ready.ready, ready.rest), (true, BigInt.from(3)));
  });

  test('what a circle costs, in words', () {
    expect(payWords(pay(price: one * BigInt.from(10))), '10 Stardust, for life');
    expect(payWords(pay(price: one * BigInt.from(10), days: 30)), '10 Stardust every 30 days');
    expect(payWords(pay(price: one, days: 1, post: one ~/ BigInt.from(4))), '1 Stardust a day · 0.25 Stardust a post');
  });
}
