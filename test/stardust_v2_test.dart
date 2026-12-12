import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/me/chain_stardust.dart';
import 'package:ghost_messaging/me/cosmetics.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/official_relays.dart' show soulsKeptElsewhere;
import 'package:ghost_messaging/net/hub_carrier.dart' show NetSigner;
import 'package:ghost_messaging/stardust/stardust_bridge_api.dart';
import 'package:ghost_messaging/stardust/stardust_here.dart';
import 'package:ghost_messaging/stardust/stardust_typed.dart';
import 'package:ghost_messaging/stardust/stardust_v2.dart';
import 'package:ghost_messaging/stardust/stardust_voucher.dart' show Eip712;
import 'package:ghost_messaging/ui/shop_page.dart';
import 'package:ghost_messaging/ui/stardust_onchain.dart';
import 'package:ghost_messaging/ui/wallet/stardust_move.dart';
import 'package:ghost_messaging/ui/wallet/wallet_screen.dart';
import 'package:ghost_messaging/vpn/vpn.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/rpc.dart';
import 'package:ghost_messaging/wallet/wallet.dart';
import 'package:ghost_relay/secp256k1.dart';
import 'package:ghost_messaging/art/app_icon.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart';
import 'support/wallet_harness.dart';

/// Stardust v2 in the app (lib/stardust/stardust_v2.dart; Matt, 2026-12-09: "yes make it the only ledger", gas "Relay
/// pays", "Stardust off iPhone"): the souls message's `chain`, the Uplink wallet linking itself, spends and sends asked
/// of a stand-in relay that answers as the stardust-v2 protocol note says, checked, signed and followed, and the pages.
const _words = 'test test test test test test test test test test test junk';
const _address = '0x70997970C51812dc3A010C7d01b50e0d17dc79C8';
// The token this build knows: no other is signed for (the contracts' audit, 2026-12-11, L7).
const _token = '0xaeeA20c8B730bE209a62D8D82375662ac8A1D7ab';
const _bridge = '0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512';
const _friend = '0x2B5AD5c4795c026514f8317c7a215E218DcCD6cF';
final _e18 = BigInt.from(10).pow(18);

Finder _key(String k) => find.byKey(ValueKey(k));

/// Scrolls the shop until [k] is built and on screen (as test/shop_test.dart does).
Future<void> _reveal(WidgetTester tester, String k) async {
  final page = find.descendant(of: _key('shop-page'), matching: find.byType(Scrollable)).first;
  if (_key(k).evaluate().isEmpty) await tester.scrollUntilVisible(_key(k), 300, scrollable: page, maxScrolls: 20);
  await tester.ensureVisible(_key(k));
  await tester.pump();
}

class _Signer implements NetSigner {
  @override
  String get id => 'u1234';
  @override
  Uint8List get publicKey => Uint8List(33)..[0] = 2;
  @override
  Future<Uint8List> sign(List<int> message) async => Uint8List(64);
}

/// A relay with Stardust v2 on, as its `/stardust` routes answer.
class _Relay {
  final asked = <({String path, Map body})>[];
  bool v2 = true;
  String? wallet = _address.toLowerCase();

  /// What /stardust/spend refuses with, once each, and what /stardust/sign does.
  final refuse = <String>[];
  final refuseSign = <String>[];

  /// What it gets wrong in the typed data it asks for: another price, another wallet, another chain.
  int? price;
  String? from;
  int chain = 10143;
  String? thing;

  /// The friend's wallet, where they have one: a send to them is a Transfer.
  String? friendWallet;

  /// What /stardust/spent says, in turn; the last again once they're used.
  List<String> states = ['done'];
  int _state = 0;

  /// Called as a signature comes in (a test's websocket).
  void Function(String ask)? onSigned;

  final signed = <({String ask, StardustTyped typed, String sig})>[];
  final _asks = <String, StardustTyped>{};
  int _n = 0;

  ({int status, Map<String, String> headers, Uint8List body}) _json(Object j, [int status = 200]) => (status: status, headers: const <String, String>{}, body: Uint8List.fromList(utf8.encode(jsonEncode(j))));

  Future<({int status, Map<String, String> headers, Uint8List body})> call(String method, Uri url, Map<String, String> headers, List<int> body, {required int most}) async {
    if (method == 'GET') {
      return _json({'on': true, 'chain': 10143, 'signer': _friend, if (v2) 'v2': {'chain': 10143, 'token': _token, 'bridge': _bridge, 'spender': _friend, 'deep': 1}});
    }
    final j = jsonDecode(utf8.decode(body)) as Map;
    final what = url.pathSegments.last;
    asked.add((path: url.path, body: j));
    switch (what) {
      case 'wallet':
        wallet = (j['address'] as String).toLowerCase();
        return _json({'ok': true, 'wallet': wallet, 'ready': 0, 'moved': 300});
      case 'spend':
        if (refuse.isNotEmpty) return _json({'ok': false, 'error': refuse.removeAt(0)}, 409);
        final kind = j['kind'];
        final n = price ?? switch (kind) { 'shop' => 5000, 'vpn' => (j['gb'] as int) * 10, _ => j['n'] as int };
        final transfer = kind == 'send' && friendWallet != null;
        final id = kind == 'shop' ? 'shop:${j['item']}' : '$kind:${j['id']}';
        final message = {
          'from': from ?? EthAddress.checksummed(wallet!),
          if (transfer) 'to': friendWallet,
          'amount': '${_e18 * BigInt.from(n)}',
          if (!transfer) 'what': '0x${NetCrypto.hex(StardustTypes.what(thing ?? id))}',
          'nonce': '${_n++}',
          'deadline': 4102444800,
        };
        final ask = NetCrypto.hex(List.filled(16, _n));
        final typed = {'domain': {'name': 'Stardust', 'version': '2', 'chainId': chain, 'verifyingContract': _token}, 'primaryType': transfer ? 'Transfer' : 'Spend', 'message': message};
        _asks[ask] = StardustTyped.fromJson(typed)!;
        return _json({'ok': true, 'ask': ask, 'n': n, 'says': 'Shop', 'typed': typed});
      case 'sign':
        if (refuseSign.isNotEmpty) return _json({'ok': false, 'error': refuseSign.removeAt(0)}, 409);
        final ask = j['ask'] as String, sig = j['sig'] as String;
        final typed = _asks[ask]!;
        // The relay's own check: the signature is the wallet's, over the digest itself.
        if (Eip712.signer(typed.digest, NetCrypto.unhex(sig.substring(2)))?.toLowerCase() != wallet) return _json({'ok': false, 'error': 'bad_wallet'}, 409);
        signed.add((ask: ask, typed: typed, sig: sig));
        onSigned?.call(ask);
        return _json({'ok': true, 'state': 'sent', 'tx': '0x${'ab' * 32}'});
      case 'spent':
        final s = states[_state < states.length ? _state++ : states.length - 1];
        return _json({'ok': true, 'state': s, 'tx': '0x${'ab' * 32}', 'kind': 'shop'});
    }
    return _json({'ok': false, 'error': 'bad_request'}, 404);
  }
}

Map<String, Object?> _chain({String? wallet = _address, int balance = 900, int locked = 0, int coming = 0, int spending = 0, List<Map<String, int>> held = const []}) =>
    {'chain': 10143, 'token': _token, 'wallet': wallet?.toLowerCase(), 'balance': balance, 'coming': coming, 'spending': spending, 'locked': locked, 'held': held};

/// A chain that answers every balance with nothing, so a page that reads one never dials out.
ChainRpc _rpc(WalletChain c) => ChainRpc(c, post: (url, body) async => (status: 200, body: jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': '0x0'})));

void main() {
  late FakeWcRelay wc;
  final wallets = <Wallet>[];

  Wallet newWallet({bool words = true}) {
    final w = Wallet(config: testConfig, vault: MemoryVault(), dial: wc.dial, open: (_) async => true, rpc: _rpc, write: (_, _) async => true, words: () async => words ? _words.split(' ') : null);
    wallets.add(w);
    return w;
  }

  StardustV2 v2For(_Relay r, Wallet w) => StardustV2(wallet: w, api: () => StardustBridgeApi(hubUrl: 'wss://satellite.im/hub', signer: _Signer(), transport: r.call), wait: (_) async {}, tries: 5);

  setUp(() => wc = FakeWcRelay());
  tearDown(() async {
    for (final w in wallets) {
      await w.shut();
    }
    wallets.clear();
    Me.instance.seedChain(null);
    Me.instance.seedLocked(null);
    Me.instance.seedSouls(0);
    Me.instance.asking = null;
    StardustHere.testAsIPhone(null);
  });

  group('the souls message', () {
    test('its chain map is read: the wallet, the balance, what is coming, being spent, locked and held', () {
      Me.instance.hear({
        'dir': 'souls',
        'n': 850,
        'chain': _chain(balance: 900, coming: 50, spending: 50, locked: 0, held: [{'n': 20, 'until': 1767225600000}, {'n': 5, 'until': 1767312000000}]),
      });
      final c = Me.instance.chain!;
      expect([c.chain, c.token, c.wallet, c.balance, c.coming, c.spending, c.locked, c.heldN], [10143, _token, _address.toLowerCase(), 900, 50, 50, 0, 25]);
      expect(c.heldUntil, DateTime.utc(2026, 1, 1));
      expect(Me.instance.souls, 850);
      expect(c.linkedTo(_address), isTrue);
      expect(ChainStardust.from(c.toJson()), c);
    });

    test('with no wallet, all of it is locked; a souls message with no chain is v2 off', () {
      Me.instance.hear({'dir': 'souls', 'n': 0, 'chain': _chain(wallet: null, balance: 0, locked: 1200)});
      expect(Me.instance.chain!.wallet, isNull);
      expect(Me.instance.chain!.locked, 1200);
      Me.instance.hear({'dir': 'souls', 'n': 40});
      expect(Me.instance.chain, isNull);
    });

    test('what isn\'t a chain map is not read as one', () {
      expect(ChainStardust.from({'chain': 10143}), isNull);
      expect(ChainStardust.from({'chain': '10143', 'token': _token}), isNull);
      expect(ChainStardust.from({'chain': 10143, 'token': _token, 'wallet': 'maya', 'balance': -4, 'held': [{'n': 'x'}]}), const ChainStardust(chain: 10143, token: _token));
    });

    test('the websocket\'s stardust-spent is handed on', () async {
      final heard = <Map>[];
      final sub = Me.instance.stardustSpent.stream.listen(heard.add);
      Me.instance.hear({'dir': 'stardust-spent', 'ask': 'a' * 32, 'state': 'done', 'kind': 'shop', 'item': 'np:galaxy'});
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(heard.single['state'], 'done');
    });
  });

  group('on another of Uplink\'s relays', () {
    test('the box keeps the Stardust: the nearest relay\'s own count isn\'t taken', () {
      expect(soulsKeptElsewhere('wss://yto.deepspaceshipping.co/hub'), isTrue);
      expect(soulsKeptElsewhere('wss://deepspaceshipping.co/hub'), isFalse, reason: 'the box itself');
      expect(soulsKeptElsewhere('wss://relay.example.org/hub'), isFalse, reason: 'a relay of someone\'s own counts its own');
    });

    test('what the box says of the account is taken as its souls message is (POST /stardust/souls)', () async {
      final me = Me.instance;
      me.soulsAsk = () async => {'ok': true, 'n': 62122, 'special': ['founder', 'alpha'], 'chain': _chain(balance: 62122)};
      addTearDown(() => me.soulsAsk = null);
      await me.soulsFromBox(now: true);
      expect(me.souls, 62122);
      expect(me.chain?.balance, 62122);
      expect(me.special, ['founder', 'alpha']);
      // The box unreachable: what was kept stays.
      me.soulsAsk = () async => throw StardustMoveError.of('unreachable');
      await me.soulsFromBox(now: true);
      expect(me.souls, 62122);
    });
  });

  group('linking itself', () {
    test('v2 on and no wallet linked: the Uplink wallet links with one personal-sign, no prompt, once', () async {
      final r = _Relay()..wallet = null;
      final v = v2For(r, newWallet());
      Me.instance.seedChain(_chain(wallet: null, balance: 0, locked: 300));
      expect(await v.autoLink(), isTrue);
      final b = r.asked.single.body;
      expect(r.asked.single.path, '/stardust/wallet');
      expect(b['address'], _address);
      final words = 'Uplink Stardust: link ${_address.toLowerCase()} to u1234 at ${b['at']}';
      expect(Secp256k1.signer(utf8.encode(words), NetCrypto.unhex((b['sig'] as String).substring(2))), _address.toLowerCase());
      expect(await v.autoLink(), isFalse, reason: 'tried once in ten minutes');
      expect(r.asked, hasLength(1));
    });

    test('not where the relay says no v2, a wallet is linked already, or the device has no recovery words', () async {
      final off = _Relay()..v2 = false;
      Me.instance.seedChain(_chain(wallet: null));
      expect(await v2For(off, newWallet()).autoLink(), isFalse);
      expect(off.asked, isEmpty);
      final r = _Relay();
      expect(await v2For(r, newWallet(words: false)).autoLink(), isFalse);
      Me.instance.seedChain(_chain());
      expect(await v2For(r, newWallet()).autoLink(), isFalse);
      Me.instance.seedChain(null);
      expect(await v2For(r, newWallet()).autoLink(), isFalse, reason: 'v2 off');
      expect(r.asked, isEmpty);
    });

    test('another wallet linked: nothing is spent from here, and one press links this one instead', () async {
      final r = _Relay()..wallet = _friend.toLowerCase();
      final w = newWallet();
      await w.load();
      final v = v2For(r, w);
      Me.instance.seedChain(_chain(wallet: _friend));
      expect([v.linkedHere, v.otherLinked], [false, true]);
      await expectLater(v.buy('np:galaxy', 5000), throwsA(isA<StardustSpendError>().having((e) => e.code, 'code', 'other_wallet')));
      expect(r.asked, isEmpty);
      expect(await v.link(), 300);
      expect(r.wallet, _address.toLowerCase());
    });
  });

  group('spending', () {
    Future<(StardustV2, _Relay)> ready({_Relay? relay}) async {
      final r = relay ?? _Relay();
      final w = newWallet();
      await w.load();
      Me.instance.seedChain(_chain());
      return (v2For(r, w), r);
    }

    test('the shop: asked, checked, signed as EIP-712 by the wallet, and followed until final', () async {
      final (v, r) = await ready();
      r.states = ['sent', 'done'];
      final done = await v.buy('np:galaxy', 5000);
      expect(done.done, isTrue);
      expect(done.tx, '0x${'ab' * 32}');
      expect(r.asked.map((a) => a.path), ['/stardust/spend', '/stardust/sign', '/stardust/spent', '/stardust/spent']);
      expect(r.asked.first.body, {'kind': 'shop', 'item': 'np:galaxy'});
      final s = r.signed.single;
      expect(s.sig, matches(RegExp(r'^0x[0-9a-f]{130}$')));
      expect(Eip712.signer(s.typed.digest, NetCrypto.unhex(s.sig.substring(2))), _address);
      expect(s.typed.amount, _e18 * BigInt.from(5000));
    });

    test('the websocket\'s word that it is final is enough', () async {
      final (v, r) = await ready();
      r.states = ['sent'];
      r.onSigned = (ask) => v.hear({'dir': 'stardust-spent', 'ask': ask, 'state': 'done', 'kind': 'shop'});
      expect((await v.buy('np:galaxy', 5000)).done, isTrue);
      expect(r.asked.map((a) => a.path), isNot(contains('/stardust/spent')));
    });

    test('still on its way after a while: said as sent, not as a failure', () async {
      final (v, r) = await ready();
      r.states = ['sent'];
      final done = await v.buy('np:galaxy', 5000);
      expect([done.done, done.state], [false, 'sent']);
    });

    test('failed on the chain: said, and nothing is said to be bought', () async {
      final (v, r) = await ready();
      r.states = ['failed'];
      await expectLater(v.buy('np:galaxy', 5000), throwsA(isA<StardustSpendError>().having((e) => e.message, 'message', contains('didn\'t go through'))));
    });

    for (final (what, wrong) in [
      ('another price than shown', (_Relay r) => r.price = 4000),
      ('another wallet\'s', (_Relay r) => r.from = _friend),
      ('another chain', (_Relay r) => r.chain = 143),
      ('another thing than the one bought', (_Relay r) => r.thing = 'shop:np:squiggle'),
    ]) {
      test('typed data for $what is never signed', () async {
        final (v, r) = await ready();
        wrong(r);
        await expectLater(v.buy('np:galaxy', 5000), throwsA(isA<StardustSpendError>().having((e) => e.code, 'code', 'bad_ask')));
        expect(r.asked.map((a) => a.path), ['/stardust/spend']);
        expect(r.signed, isEmpty);
      });
    }

    test('each refusal in plain words; one already theirs is no refusal', () async {
      final (v, r) = await ready();
      for (final (code, words) in [
        ('not_enough', 'You don\'t have enough Stardust for that yet.'),
        ('item', 'That isn\'t sold in the shop.'),
        ('daily_limit', 'That\'s all the Stardust you can send today.'),
        ('paused', 'Stardust is paused while something is checked. Your Stardust is safe; try again later.'),
        ('no_wallet', 'Link your Uplink wallet first. It links itself on a device that has your recovery words.'),
      ]) {
        r.refuse.add(code);
        await expectLater(v.buy('np:galaxy', 5000), throwsA(isA<StardustSpendError>().having((e) => e.message, 'message', words)), reason: code);
      }
      r.refuse.add('owned');
      final owned = await v.buy('np:galaxy', 5000);
      expect([owned.done, owned.owned], [true, true]);
      expect(r.signed, isEmpty);
      for (final code in ['no_wallet', 'not_enough', 'item', 'needs', 'pack', 'buy_cap', 'amount', 'yourself', 'no_receiver', 'daily_limit', 'id_used', 'paused', 'off', 'stale', 'bad_wallet', 'expired']) {
        expect(stardustSpendWords(code), isNot('The relay didn\'t do it.'), reason: code);
      }
    });

    test('stale (another spend went first): asked again once, with the next nonce', () async {
      final (v, r) = await ready();
      r.refuseSign.add('stale');
      expect((await v.buy('np:galaxy', 5000)).done, isTrue);
      expect(r.asked.where((a) => a.path == '/stardust/spend'), hasLength(2));
      expect(r.signed.single.typed.nonce, BigInt.one);
    });

    test('a send to a friend with a wallet is a Transfer; to one without, a Spend kept for them under send:<id>', () async {
      final (v, r) = await ready();
      final id = 'cd' * 16;
      r.friendWallet = _friend;
      await v.send('f' * 32, 20, id);
      expect(r.asked.first.body, {'kind': 'send', 'to': 'f' * 32, 'n': 20, 'id': id});
      expect([r.signed.last.typed.transfer, r.signed.last.typed.to], [true, _friend]);
      r.friendWallet = null;
      await v.send('f' * 32, 20, id);
      expect(r.signed.last.typed.transfer, isFalse);
      expect(r.signed.last.typed.what, StardustTypes.what('send:$id'));
    });

    test('a send to a friend who signed which wallet is theirs goes nowhere else, nor to the relay to keep', () async {
      final (v, r) = await ready();
      final id = 'ce' * 16;
      r.friendWallet = _bridge;
      final refused = throwsA(isA<StardustSpendError>().having((e) => e.code, 'code', 'friend_wallet'));
      await expectLater(v.send('f' * 32, 20, id, wallet: _friend), refused);
      r.friendWallet = null;
      await expectLater(v.send('f' * 32, 20, id, wallet: _friend), refused);
      expect(r.signed, isEmpty);
      r.friendWallet = _friend;
      await v.send('f' * 32, 20, id, wallet: _friend);
      expect(r.signed.single.typed.to, _friend);
    });

    test('this account\'s wallet is told while it is the one linked and held here', () async {
      final (v, _) = await ready();
      final told = <String>[];
      v.onLinkedHere = (chain, address) => told.add('$chain $address');
      v.watch();
      expect(told.toSet(), {'10143 $_address'});
    });

    test('VPN data: a Spend at the price shown, then the usage asked again', () async {
      final (v, r) = await ready();
      final asked = <String>[];
      final vpn = Vpn(
        authority: Uri.parse('https://auth.test/vpn'),
        signer: () => _Signer(),
        vault: MemoryVpnVault(),
        offered: false,
        stardust: v,
        onStardust: (_) {},
        askStardust: () {},
        transport: (method, url, headers, body, {required int most}) async {
          asked.add('$method ${url.path}');
          final j = url.path.endsWith('nodes') ? {'ok': true, 'nodes': [], 'stardustPerGb': 10, 'packs': [5, 20]} : {'ok': true, 'usage': null};
          return (status: 200, headers: const <String, String>{}, body: Uint8List.fromList(utf8.encode(jsonEncode(j))));
        },
      );
      await vpn.loadNodes();
      expect(await vpn.buy(5), isTrue);
      expect(r.asked.first.body['kind'], 'vpn');
      expect(r.asked.first.body['gb'], 5);
      expect(r.signed.single.typed.amount, _e18 * BigInt.from(50));
      expect(asked, ['GET /vpn/nodes', 'POST /vpn/usage'], reason: 'never /vpn/buy');
      r.refuse.add('buy_cap');
      expect(await vpn.buy(20), isFalse);
      expect(vpnProblemWords(vpn.buyProblem!), 'That\'s more VPN data than a wallet can buy in 30 days.');
    });

    test('a relay without v2: the old way, and its word that the chain has it now asks again', () async {
      final r = _Relay();
      final v = v2For(r, newWallet());
      final asked = <Map>[];
      Me.instance.asking = (what) async {
        asked.add(what);
        return {'dir': 'shop-buy', 'ok': true, 'n': 0, 'owned': ['np:galaxy']};
      };
      expect((await buyWithStardust('np:galaxy', 5000, v2: v)).done, isTrue);
      expect(asked.single, {'dir': 'shop-buy', 'item': 'np:galaxy'});
      expect(r.asked, isEmpty);
      Me.instance.asking = (what) async => {'dir': 'shop-buy', 'ok': false, 'err': 'chain'};
      await expectLater(buyWithStardust('np:galaxy', 5000, v2: v), throwsA(isA<StardustSpendError>().having((e) => e.code, 'code', 'moving')));
      Me.instance.forgetOwned();
    });
  });

  group('the pages', () {
    final was = StardustV2.instance;
    tearDown(() {
      StardustV2.instance = was;
      CosmeticCatalog.testPieces = [];
    });

    Future<void> pump(WidgetTester tester, Widget page, {TextDirection? direction, Size size = const Size(412, 892)}) async {
      final sheet = await loadSheet(tester);
      await pumpScreen(tester, sheet, page, AppState(), direction: direction, size: size);
    }

    Widget card(ChainStardust c, StardustV2 v) => Center(child: Padding(padding: const EdgeInsets.all(16), child: ChainStardustCard(chain: c, v2: v)));

    testWidgets('no wallet yet: locked, saying why, with linking at a press', (tester) async {
      final r = _Relay()..wallet = null;
      final w = newWallet();
      await tester.runAsync(w.load);
      final v = v2For(r, w);
      Me.instance.seedChain(_chain(wallet: null, balance: 0, locked: 1200, held: [{'n': 20, 'until': 1767225600000}]));
      await pump(tester, card(Me.instance.chain!, v));
      expect(find.text('1,200 stardust locked').evaluate().isNotEmpty || find.text('1200 stardust locked').evaluate().isNotEmpty, isTrue);
      expect(_key('souls-chain-why'), findsOneWidget);
      expect(_key('souls-chain-held'), findsOneWidget);
      expect(_key('souls-chain-balance'), findsNothing);
      expect(find.text('Link your Uplink wallet'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(_key('souls-chain-link'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      expect(r.asked.single.path, '/stardust/wallet');
    });

    testWidgets('another wallet linked: says spends can\'t be signed here, and offers this one instead', (tester) async {
      final w = newWallet();
      await tester.runAsync(w.load);
      final v = v2For(_Relay(), w);
      Me.instance.seedChain(_chain(wallet: _friend, balance: 400, coming: 30));
      await pump(tester, card(Me.instance.chain!, v));
      expect(_key('souls-chain-balance'), findsOneWidget);
      expect(_key('souls-chain-coming'), findsOneWidget);
      expect(_key('souls-chain-other'), findsOneWidget);
      expect(find.text('Link this wallet instead'), findsOneWidget);
    });

    testWidgets('right to left, each line\'s icon is at the right and its words to its left', (tester) async {
      final w = newWallet();
      await tester.runAsync(w.load);
      final v = v2For(_Relay(), w);
      Me.instance.seedChain(_chain(balance: 400, coming: 30, spending: 10));
      await pump(tester, card(Me.instance.chain!, v), direction: TextDirection.rtl);
      for (final k in ['souls-chain-balance', 'souls-chain-coming']) {
        final row = _key(k);
        final icon = tester.getRect(find.descendant(of: row, matching: find.byType(AppIcon)).first);
        final words = tester.getRect(find.descendant(of: row, matching: find.byType(Text)).first);
        expect(icon.left, greaterThan(words.right - 1), reason: k);
      }
    });

    // Drawn into test/shots/ with `--update-goldens`: light and dark, and mirrored.
    for (final dark in [false, true]) {
      for (final rtl in [false, true]) {
        testWidgets('the card drawn ${dark ? 'dark' : 'light'}${rtl ? ' rtl' : ''}', (tester) async {
          if (!autoUpdateGoldenFiles) return;
          final w = newWallet();
          await tester.runAsync(w.load);
          final v = v2For(_Relay(), w);
          Me.instance.seedChain(_chain(wallet: _friend, balance: 400, coming: 30, spending: 10, held: [{'n': 20, 'until': 1767225600000}]));
          final sheet = await loadSheet(tester);
          final state = AppState()..setTheme(dark ? 'dark' : 'light');
          await pumpScreen(tester, sheet, card(Me.instance.chain!, v), state, direction: rtl ? TextDirection.rtl : TextDirection.ltr);
          await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/stardust-chain-card-${dark ? 'dark' : 'light'}${rtl ? '-rtl' : ''}.png'));
        });
      }
    }

    testWidgets('the shop on an iPhone: pieces shown, nothing to buy them with', (tester) async {
      const aurora = Cosmetic(CosmeticKind.name, 'test-aurora', 'Test Aurora', Color(0xFF46AAFF), style: NameStyle.gradient, price: 500);
      CosmeticCatalog.testPieces = [aurora];
      Me.instance.seedSouls(700);
      final h = await SpaceHarness.load(tester);
      await h.shoot(tester, const ShopPage(), 'shop-v2-off-iphone', dir: '../build/shots');
      await _reveal(tester, 'shop-action-test-aurora');
      expect(_key('shop-action-test-aurora'), findsOneWidget, reason: 'Buy, off an iPhone');
      StardustHere.testAsIPhone(true);
      await h.shoot(tester, const ShopPage(), 'shop-v2-iphone', dir: '../build/shots');
      await _reveal(tester, 'shop-item-test-aurora');
      expect(_key('shop-item-test-aurora'), findsOneWidget);
      expect(_key('shop-action-test-aurora'), findsNothing);
      await tester.tap(_key('shop-item-test-aurora'));
      await settle(tester);
      expect(find.text('Buy for {price} Stardust'.replaceAll('{price}', '500')), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('the shop with v2 on: Buy asks the relay for a Spend and signs it', (tester) async {
      const aurora = Cosmetic(CosmeticKind.name, 'test-aurora', 'Test Aurora', Color(0xFF46AAFF), style: NameStyle.gradient, price: 500);
      CosmeticCatalog.testPieces = [aurora];
      final r = _Relay()..price = 500;
      final w = newWallet();
      await tester.runAsync(w.load);
      StardustV2.instance = v2For(r, w);
      Me.instance.seedChain(_chain());
      Me.instance.seedSouls(900);
      final h = await SpaceHarness.load(tester);
      await h.shoot(tester, const ShopPage(), 'shop-v2', dir: '../build/shots');
      await _reveal(tester, 'shop-action-test-aurora');
      await tester.tap(_key('shop-action-test-aurora'));
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.text('Buy').last);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await settle(tester);
      expect(r.asked.first.body, {'kind': 'shop', 'item': 'ne:test-aurora'});
      expect(r.signed, hasLength(1));
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('Settings › Wallet with v2 on: the chain\'s Stardust, no Withdraw or Deposit, links to v2\'s token', (tester) async {
      final w = newWallet();
      await tester.runAsync(w.load);
      StardustV2.instance = v2For(_Relay(), w);
      Me.instance.seedChain(_chain(balance: 900));
      final opened = <String>[];
      await pump(tester, SingleChildScrollView(child: WalletScreen(wallet: w, pane: true, open: (url) async {
        opened.add(url);
        return true;
      })), size: const Size(412, 3000));
      expect(find.text('900 SDUST'), findsOneWidget);
      // The row opens this wallet's Stardust on the explorer (Matt, 2026-12-10: "Show stardust in wallet setting page
      // with link to block explorer").
      await tester.tap(_key('wallet-own-stardust'));
      await tester.pump();
      expect(opened, ['https://testnet.monadscan.com/token/$_token?a=$_address']);
      // It follows the relay's word on the balance.
      Me.instance.seedChain(_chain(balance: 950));
      await tester.pump();
      expect(find.text('950 SDUST'), findsOneWidget);
      expect(_key('wallet-own-withdraw'), findsNothing);
      expect(_key('wallet-own-deposit'), findsNothing);
      expect(find.text('0xaeeA…D7ab'), findsOneWidget, reason: 'v2\'s token, not v1\'s');
      await pump(tester, StardustMoveScreen(deposit: false, wallet: w));
      expect(_key('stardust-move-chain-only'), findsOneWidget);
      expect(_key('stardust-move-go'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    });

    testWidgets('Settings › Wallet, the Uplink wallet\'s page with another wallet linked: no Stardust of its own shown', (tester) async {
      final w = newWallet();
      await tester.runAsync(w.load);
      StardustV2.instance = v2For(_Relay(), w);
      // Linked to a WalletConnect wallet (MetaMask), not this one (Matt, 2026-12-10: "once that wallet is linked the
      // built in wallet shouldn't show balances").
      Me.instance.seedChain(_chain(wallet: '0x3c44cdddb6a900fa2b585dd299e03d12fa4293bc', balance: 62122));
      await pump(tester, SingleChildScrollView(child: WalletScreen(wallet: w, pane: true, open: (url) async => true)), size: const Size(412, 3000));
      expect(_key('wallet-own-address'), findsOneWidget);
      expect(_key('wallet-own-stardust'), findsNothing);
      expect(_key('stardust-links'), findsNothing);
      expect(find.textContaining('SDUST'), findsNothing);
      // Linked to this one again: its Stardust shows.
      Me.instance.seedChain(_chain(balance: 62122));
      await tester.pump();
      expect(find.text('62122 SDUST'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    });

    testWidgets('Settings › Wallet with another wallet connected: the linked wallet\'s Stardust, opening the explorer', (tester) async {
      final w = newWallet();
      await tester.runAsync(w.load);
      final theirs = FakeWallet(wc);
      await tester.runAsync(() async {
        await w.startConnecting();
        theirs.pair(w.connectUri!);
        for (var i = 0; i < 50 && w.session == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      expect(w.usingOwn, isFalse);
      StardustV2.instance = v2For(_Relay(), w);
      Me.instance.seedChain(_chain(balance: 900));
      final opened = <String>[];
      await pump(tester, SingleChildScrollView(child: WalletScreen(wallet: w, pane: true, open: (url) async {
        opened.add(url);
        return true;
      })), size: const Size(412, 3000));
      expect(find.text('CONNECTED WALLET'), findsOneWidget);
      expect(find.text('STARDUST ON MONAD TESTNET'), findsOneWidget);
      expect(find.text('900 SDUST'), findsOneWidget);
      expect(find.text('0x7099…79C8'), findsOneWidget, reason: 'the wallet the Stardust is in, the one linked');
      for (final k in ['stardust-link-held', 'stardust-link-mine', 'stardust-link-token']) {
        await tester.tap(_key(k));
        await tester.pump();
      }
      final mine = 'https://testnet.monadscan.com/token/$_token?a=$_address';
      expect(opened, [mine, mine, 'https://testnet.monadscan.com/token/$_token']);

      // No wallet linked yet: no balance to say, the connected wallet's own Stardust on the explorer.
      Me.instance.seedChain(_chain(wallet: null, balance: 0, locked: 300));
      await tester.pump();
      expect(_key('stardust-link-held'), findsNothing);
      opened.clear();
      await tester.tap(_key('stardust-link-mine'));
      await tester.pump();
      expect(opened, ['https://testnet.monadscan.com/token/$_token?a=$myAddress']);

      // An iPhone shows none of it, as on the Uplink wallet's page.
      StardustHere.testAsIPhone(true);
      Me.instance.seedChain(_chain(balance: 900));
      await tester.pump();
      expect(_key('stardust-links'), findsNothing);
      expect(find.text('900 SDUST'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    });
  });

  test('GET /stardust\'s v2 is read, and none is v2 off', () async {
    final r = _Relay();
    final api = StardustBridgeApi(hubUrl: 'wss://satellite.im/hub', signer: _Signer(), transport: r.call);
    final info = (await api.v2())!;
    expect([info.chain, info.token, info.bridge, info.deep], [10143, _token, _bridge, 1]);
    expect(info.onChain.tokenPage, 'https://testnet.monadscan.com/token/$_token');
    expect(await StardustBridgeApi(hubUrl: 'wss://satellite.im/hub', signer: _Signer(), transport: (_Relay()..v2 = false).call).v2(), isNull);
    expect(StardustMoveError.wordsFor('chain_only'), 'Your Stardust is in your wallet already.');
  });
}
