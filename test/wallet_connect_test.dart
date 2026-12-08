import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/pay_card.dart';
import 'package:ghost_messaging/wallet/wallet.dart';
import 'package:ghost_messaging/wallet/wc/wc_client.dart';
import 'package:ghost_messaging/wallet/wc/wc_crypto.dart';
import 'package:ghost_messaging/wallet/wc/wc_relay.dart';

import 'support/wallet_harness.dart';

/// Connecting a wallet and asking it to send (lib/wallet/wallet.dart, lib/wallet/wc/), against a stand-in relay and a
/// stand-in wallet that keep to WalletConnect's protocol (test/support/wallet_harness.dart): the pairing and what is
/// asked for in it, a refusal, a wallet with neither chain, the session kept and read back, a transfer approved,
/// refused and answered late, a line that drops while the person is away in their wallet, and the session ended from
/// the wallet's side.
void main() {
  late FakeWcRelay relay;
  late FakeWallet theirs;
  late MemoryVault vault;
  late FakeChain monad;
  late List<({String address, String words})> written;
  final wallets = <Wallet>[];

  Wallet make({bool phone = false, List<String>? opened}) {
    final w = Wallet(
      config: testConfig,
      vault: vault,
      dial: relay.dial,
      phone: phone,
      open: (url) async {
        opened?.add(url);
        return true;
      },
      rpc: (chain) => monad.rpc,
      write: (address, words) async {
        written.add((address: address, words: words));
        return true;
      },
    );
    wallets.add(w);
    return w;
  }

  /// Lets everything already under way run to where it waits.
  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<Wallet> connected({bool phone = false, List<String>? opened}) async {
    final w = make(phone: phone, opened: opened);
    await w.startConnecting();
    theirs.pair(w.connectUri!);
    await settle();
    expect(w.session, isNotNull, reason: w.connectProblem);
    return w;
  }

  setUp(() {
    relay = FakeWcRelay();
    theirs = FakeWallet(relay);
    vault = MemoryVault();
    monad = FakeChain(WalletChain.monad);
    written = [];
  });

  tearDown(() async {
    for (final w in wallets) {
      await w.shut();
    }
    wallets.clear();
  });

  test('the relay is dialled with the project, a token signed by this install and what kind of client this is', () async {
    final w = make();
    await w.startConnecting();
    final u = Uri.parse(relay.dialled.single);
    expect('${u.scheme}://${u.host}', 'wss://relay.walletconnect.org');
    expect(u.queryParameters['projectId'], testProjectId);
    expect(u.queryParameters['ua'], 'wc-2/uplink-dart-test/test/test');
    expect(u.queryParameters['origin'], 'test');
    final token = u.queryParameters['auth']!.split('.');
    final claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(token[1])))) as Map;
    expect(claims['aud'], 'wss://relay.walletconnect.org');
    expect(claims['iss'], startsWith('did:key:z6Mk'));
    // The key it signs in with was made and kept, and is the one used the next time.
    final seed = (jsonDecode(vault.kept!) as Map)['seed'] as String;
    expect(seed.length, 64);
    final again = make();
    await again.startConnecting();
    final next = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(Uri.parse(relay.dialled.last).queryParameters['auth']!.split('.')[1])))) as Map;
    expect(next['iss'], claims['iss']);
    expect(next['sub'], isNot(claims['sub']), reason: 'each connection has a name of its own');
  });

  test('a build with no project id connects nothing and says so, with nothing dialled', () async {
    final w = Wallet(config: const WcRelayConfig(projectId: ''), vault: vault, dial: relay.dial);
    wallets.add(w);
    expect(w.setUp, isFalse);
    await w.startConnecting();
    expect(w.connectUri, isNull);
    expect(w.connectProblem, 'Wallet connections aren\'t set up in this build of Uplink.');
    expect(relay.dialled, isEmpty);
  });

  test('pairing: the proposal asks for both chains, a transfer and signing words, the wallet approves, and the session is kept', () async {
    final w = make();
    var told = 0;
    w.addListener(() => told++);
    await w.startConnecting();
    final uri = w.connectUri!;
    expect(uri, startsWith('wc:'));
    expect(w.connecting, isTrue);
    expect(w.session, isNull);

    theirs.pair(uri);
    await settle();

    // What the wallet was asked for: both chains, the method a transfer needs and the one that signs words (the VPN's),
    // nothing required.
    final asked = (theirs.proposal!['params'] as Map);
    expect(asked['requiredNamespaces'], isEmpty);
    expect((asked['optionalNamespaces'] as Map)['eip155'], {
      'chains': ['eip155:1', 'eip155:143', 'eip155:8453'],
      'methods': ['eth_sendTransaction', 'personal_sign'],
      'events': ['chainChanged', 'accountsChanged'],
    });
    expect((asked['proposer'] as Map)['metadata'], Wallet.metadata);
    expect(asked['relays'], [
      {'protocol': 'irn'},
    ]);
    expect(asked['pairingTopic'], Uri.parse(uri).path.split('@').first);
    // The proposal was left for five minutes as a proposal, and asks the relay to wake the wallet.
    expect(relay.published.first, (topic: asked['pairingTopic'], tag: 1100, ttl: 300, prompt: true));

    final s = w.session!;
    expect(w.connecting, isFalse);
    expect(w.connectUri, isNull);
    expect(s.peer.name, 'Test Wallet');
    expect(s.peer.universal, 'https://wallet.example/');
    expect(s.topic, theirs.sessionTopic);
    expect(w.chains, [WalletChain.ethereum, WalletChain.monad]);
    expect(w.addressOn(WalletChain.monad), myAddress);
    expect(w.shareable, const WalletAddress(address: myAddress, chains: [1, 143]));
    expect(theirs.settled, isTrue, reason: 'the settlement was answered');
    expect(relay.published.where((p) => p.tag == 1103).single.ttl, 300);
    expect(told, greaterThan(1));

    // Every request of the relay's was answered with its own number, digit for digit, though it is too long for an
    // integer here.
    expect(relay.conns.single.acks.keys, everyElement(startsWith('99999999999999999')));
    expect(relay.conns.single.acks.values, everyElement(contains('"result":true')));

    // Kept on the device, and there again for an app started afresh: nothing is paired a second time.
    final kept = jsonDecode(vault.kept!) as Map;
    expect((kept['session'] as Map)['t'], s.topic);
    final later = make();
    await later.load();
    expect(later.session!.topic, s.topic);
    expect(later.session!.peer.name, 'Test Wallet');
    expect(later.addressOn(WalletChain.ethereum), myAddress);
  });

  test('a wallet that says no connects nothing, and says why', () async {
    theirs.approve = false;
    final w = make();
    await w.startConnecting();
    theirs.pair(w.connectUri!);
    await settle();
    expect(w.session, isNull);
    expect(w.connecting, isFalse);
    expect(w.connectProblem, 'The wallet said no. Nothing was connected.');
    expect((jsonDecode(vault.kept!) as Map).containsKey('session'), isFalse);
  });

  test('a wallet with an account on neither chain is let go of again, and the person is told', () async {
    theirs.accounts = const ['eip155:137:$myAddress'];
    final w = make();
    await w.startConnecting();
    theirs.pair(w.connectUri!);
    await settle();
    expect(w.session, isNull);
    expect(w.connectProblem, 'That wallet shared no account on Ethereum, Monad, Base or Solana.');
    expect(theirs.ended, isTrue, reason: 'the wallet is told the session is over');
  });

  test('a wallet with Ethereum alone is connected, and Monad is not offered', () async {
    theirs.accounts = const ['eip155:1:$myAddress'];
    final w = await connected();
    expect(w.chains, [WalletChain.ethereum]);
    expect(w.addressOn(WalletChain.monad), isNull);
    expect(w.shareable, const WalletAddress(address: myAddress, chains: [1]));
    await expectLater(w.send(chain: WalletChain.monad, to: mayaAddress, value: BigInt.one, address: '@maya'), throwsA(isA<WalletError>().having((e) => e.message, 'message', contains('shared no account on Monad'))));
    expect(theirs.requests, isEmpty);
  });

  test('giving up a pairing lets its topic go, and a new one can be started', () async {
    final w = make();
    await w.startConnecting();
    final first = w.connectUri!;
    w.cancelConnecting();
    await settle();
    expect(w.connecting, isFalse);
    expect(w.connectProblem, isNull);
    await w.startConnecting();
    expect(w.connectUri, isNot(first));
    theirs.pair(w.connectUri!);
    await settle();
    expect(w.session, isNotNull);
  });

  test('a transfer: the wallet is asked on the right chain, for the right coins, and its hash comes back', () async {
    final w = await connected();
    theirs.onRequest = (chain, method, params) => txHash(7);
    final hash = await w.send(chain: WalletChain.monad, to: mayaAddress, value: parseCoins('0.05')!, address: '@maya', note: 'for the pizza');
    expect(hash, txHash(7));
    final asked = theirs.requests.single;
    expect(asked.chain, 'eip155:143');
    expect(asked.method, 'eth_sendTransaction');
    // On Monad, where the gas limit is what is paid for, a plain transfer asks for exactly 21,000.
    expect(asked.params, [
      {'from': myAddress, 'to': mayaAddress, 'value': '0xb1a2bc2ec50000', 'data': '0x', 'gas': '0x5208'},
    ]);
    expect(asked.expiry, isNotNull);
    expect(relay.published.where((p) => p.tag == 1108).single, (topic: w.session!.topic, tag: 1108, ttl: 300, prompt: true));
    expect((jsonDecode(vault.kept!) as Map).containsKey('pending'), isFalse, reason: 'nothing waits once it is answered');
    expect(w.asking, isNull);
  });

  test('to a contract on Monad the wallet works out the gas, and on Ethereum it always does', () async {
    final w = await connected();
    theirs.onRequest = (chain, method, params) => txHash(1);
    monad.contracts.add(mayaAddress.toLowerCase());
    await w.send(chain: WalletChain.monad, to: mayaAddress, value: BigInt.from(5), address: '@maya');
    expect((theirs.requests.last.params as List).single, isNot(contains('gas')));
    monad.contracts.clear();
    await w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.from(5), address: '@maya');
    expect(theirs.requests.last.chain, 'eip155:1');
    expect((theirs.requests.last.params as List).single, {'from': myAddress, 'to': mayaAddress, 'value': '0x5', 'data': '0x'});
    // A chain that can't be read costs the wallet's own estimate, not the transfer.
    monad.down = true;
    await w.send(chain: WalletChain.monad, to: mayaAddress, value: BigInt.from(5), address: '@maya');
    expect((theirs.requests.last.params as List).single, isNot(contains('gas')));
  });

  test('what can\'t be a transfer is refused before the wallet is asked', () async {
    final w = await connected();
    Future<String> send(String to, BigInt value) => w.send(chain: WalletChain.ethereum, to: to, value: value, address: '@maya');
    await expectLater(send(myAddress, BigInt.one), throwsA(isA<WalletError>().having((e) => e.message, 'message', 'That is your own address.')));
    await expectLater(send(EthAddress.zero, BigInt.one), throwsA(isA<WalletError>()));
    await expectLater(send('0x5aaeb6053F3E94C9b9A09f33669435E7Ef1BeAed', BigInt.one), throwsA(isA<WalletError>()), reason: 'a wrong capital is a wrong address');
    await expectLater(send(mayaAddress, BigInt.zero), throwsA(isA<WalletError>()));
    expect(theirs.requests, isEmpty);
    final none = make();
    vault.kept = null;
    final fresh = Wallet(config: testConfig, vault: MemoryVault(), dial: relay.dial);
    wallets.add(fresh);
    await expectLater(fresh.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.one, address: '@maya'), throwsA(isA<WalletError>().having((e) => e.message, 'message', 'Connect a wallet first.')));
    expect(none.session, isNull);
  });

  test('a no in the wallet sends nothing, and says so; any other refusal is said in the wallet\'s words', () async {
    final w = await connected();
    theirs.onRequest = (chain, method, params) => const FakeWalletRefusal();
    await expectLater(
      w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.one, address: '@maya'),
      throwsA(isA<WalletError>().having((e) => e.message, 'message', 'You said no in your wallet. Nothing was sent.').having((e) => e.unsure, 'unsure', isFalse)),
    );
    theirs.onRequest = (chain, method, params) => const FakeWalletRefusal(4001, 'User denied transaction signature.');
    await expectLater(w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.one, address: '@maya'), throwsA(isA<WalletError>().having((e) => e.message, 'message', startsWith('You said no'))));
    theirs.onRequest = (chain, method, params) => const FakeWalletRefusal(-32000, 'insufficient funds for gas * price + value');
    await expectLater(
      w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.one, address: '@maya'),
      throwsA(isA<WalletError>().having((e) => e.message, 'message', 'Test Wallet couldn\'t send it: insufficient funds for gas * price + value')),
    );
    expect((jsonDecode(vault.kept!) as Map).containsKey('pending'), isFalse);
    expect(written, isEmpty);
  });

  test('the line drops while the person is in their wallet: the answer left meanwhile is heard on coming back', () async {
    final w = await connected();
    w.hold();
    final sending = w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.from(9), address: '@maya');
    await settle();
    final id = theirs.requests.single.id;
    expect(w.asking, id);
    // The app goes to the background and its connection dies; the wallet approves while nobody listens.
    relay.dropAll();
    await settle();
    theirs.answer(id, txHash(3));
    await settle();
    expect(relay.held, 1, reason: 'the answer waits on the relay');
    // Back in front: the relay is dialled again, the topic heard again, and the answer handed over.
    expect(await w.wake(), isTrue);
    expect(await sending, txHash(3));
    w.release();
  });

  test('a relay that held a message back gives it when asked for what waits', () async {
    final w = await connected();
    final sending = w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.from(9), address: '@maya');
    await settle();
    relay.lazy = true;
    theirs.answer(theirs.requests.single.id, txHash(4));
    await settle();
    expect(relay.held, 1);
    expect(await w.wake(), isTrue);
    expect(await sending, txHash(4));
  });

  test('an approval that comes after the page stopped waiting still writes its card into the chat', () async {
    final w = await connected();
    final sending = w.send(chain: WalletChain.monad, to: mayaAddress, value: parseCoins('1.5')!, address: '@maya', note: 'thanks');
    await settle();
    final id = theirs.requests.single.id;
    expect(((jsonDecode(vault.kept!) as Map)['pending'] as List).single['i'], id, reason: 'what was asked is kept while it waits');
    w.stopWaiting();
    await expectLater(sending, throwsA(isA<WalletError>().having((e) => e.unsure, 'unsure', isTrue)));
    expect(written, isEmpty);
    theirs.answer(id, txHash(5));
    await settle();
    final card = WalletPayment.of(written.single.words)!;
    expect(written.single.address, '@maya');
    expect((card.chain, card.value, card.to, card.tx, card.note), (WalletChain.monad, parseCoins('1.5'), mayaAddress, txHash(5), 'thanks'));
    expect((jsonDecode(vault.kept!) as Map).containsKey('pending'), isFalse);
    // A refusal that comes late writes nothing.
    final again = w.send(chain: WalletChain.monad, to: mayaAddress, value: BigInt.one, address: '@maya');
    await settle();
    w.stopWaiting();
    await expectLater(again, throwsA(isA<WalletError>()));
    theirs.refuse(theirs.requests.last.id);
    await settle();
    expect(written.length, 1);
  });

  test('asked before the app closed, approved while it was closed: the card is written when it is next opened', () async {
    final w = await connected();
    final sending = w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.from(2), address: '@maya');
    await settle();
    final id = theirs.requests.single.id;
    // The app is closed: nothing of it is left but what the vault holds.
    unawaited(sending.then<void>((_) {}, onError: (_) {}));
    await w.shut();
    wallets.remove(w);
    await settle();
    theirs.answer(id, txHash(6));
    await settle();
    final later = make();
    await later.load();
    await settle();
    expect(WalletPayment.of(written.single.words)!.tx, txHash(6));
    expect(written.single.address, '@maya');
  });

  test('on a phone the connected wallet is brought forward by its own link, with the request in it', () async {
    final opened = <String>[];
    final w = await connected(phone: true, opened: opened);
    expect(w.walletLink, 'https://wallet.example');
    final sending = w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.one, address: '@maya');
    await settle();
    final id = theirs.requests.single.id;
    expect(w.walletLink, 'https://wallet.example/wc?requestId=$id&sessionTopic=${w.session!.topic}');
    expect(await w.openWallet(), isTrue);
    expect(opened.single, w.walletLink);
    theirs.answer(id, txHash(8));
    await sending;
    // A computer's wallet is on the person's phone: there is nothing to open.
    final desk = await connected();
    expect(desk.walletLink, isNull);
    expect(await desk.openWallet(), isFalse);
    // A known wallet is handed a pairing by its own link.
    expect(WalletApp.known.first.pairLink('wc:abc@2?symKey=01&relay-protocol=irn'), 'https://metamask.app.link/wc?uri=wc%3Aabc%402%3FsymKey%3D01%26relay-protocol%3Dirn');
  });

  test('the wallet ends the session, or changes what it shares, and the app follows', () async {
    final w = await connected();
    final other = EthAddress.checksummed('0xd1220a0cf47c7b9be7a2e6ba89f429762e7b9adb');
    theirs.tell('wc_sessionUpdate', {
      'namespaces': {
        'eip155': {'accounts': ['eip155:1:$myAddress', 'eip155:1:$other'], 'methods': ['eth_sendTransaction'], 'events': <String>[]},
      },
    });
    await settle();
    expect(w.chains, [WalletChain.ethereum]);
    expect(w.addressOn(WalletChain.ethereum), myAddress);
    theirs.tell('wc_sessionEvent', {
      'event': {'name': 'accountsChanged', 'data': [other]},
      'chainId': 'eip155:1',
    });
    await settle();
    expect(w.addressOn(WalletChain.ethereum), other, reason: 'the account in use in the wallet is the one sent from');
    expect((jsonDecode(vault.kept!) as Map)['session']['c'], other);

    final sending = expectLater(
      w.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.one, address: '@maya'),
      throwsA(isA<WalletError>().having((e) => e.message, 'message', 'The wallet isn\'t connected any more. Nothing was sent.')),
    );
    await settle();
    theirs.tell('wc_sessionDelete', {'code': 6000, 'message': 'User disconnected.'});
    await settle();
    expect(w.session, isNull);
    await sending;
    expect((jsonDecode(vault.kept!) as Map).containsKey('session'), isFalse);
    expect(relay.published.where((p) => p.tag == 1113), hasLength(1), reason: 'the ending was answered');
  });

  test('disconnecting tells the wallet and forgets the session', () async {
    final w = await connected();
    await w.disconnect();
    await settle();
    expect(w.session, isNull);
    expect(theirs.ended, isTrue);
    expect((jsonDecode(vault.kept!) as Map).containsKey('session'), isFalse);
    expect(relay.published.where((p) => p.tag == 1112).single.ttl, 86400);
  });

  test('a relay that can\'t be reached says so, and nothing is asked', () async {
    relay.down = true;
    final w = make();
    await w.startConnecting();
    expect(w.connectUri, isNull);
    expect(w.connectProblem, WcRelayError.offline.message);
    relay.down = false;
    final ok = await connected();
    relay.dropAll();
    relay.down = true;
    await settle();
    await expectLater(
      ok.send(chain: WalletChain.ethereum, to: mayaAddress, value: BigInt.one, address: '@maya'),
      throwsA(isA<WalletError>().having((e) => e.message, 'message', '${WcRelayError.offline.message} Nothing was sent.').having((e) => e.unsure, 'unsure', isFalse)),
    );
    expect(theirs.requests, isEmpty);
    expect((jsonDecode(vault.kept!) as Map).containsKey('pending'), isFalse);
  });

  test('what a wallet says of itself is shown and trusted no further; only well-formed accounts are taken', () {
    final p = WcPeer.ofMetadata({
      'name': '  Meta\u202EMask\n ',
      'url': 'javascript:alert(1)',
      'icons': ['http://wallet.example/i.png'],
      'redirect': {'universal': 'https://metamask.app.link/', 'native': 'metamask://'},
    });
    expect(p.name, 'Meta Mask', reason: 'no mark that turns text round, no line break');
    expect(p.url, '', reason: 'only an https address is kept');
    expect(p.icon, '');
    expect(p.universal, 'https://metamask.app.link/');
    expect(WcPeer.ofMetadata({'redirect': {'universal': 'metamask://wc'}}).universal, '', reason: 'never a link that starts another app by a scheme of its own');
    expect(WcPeer.ofMetadata({'redirect': {'universal': 'https://user@bank.example/'}}).universal, '');
    expect(WcPeer.ofMetadata(null).name, 'Wallet');
    expect(WcPeer.ofMetadata({'name': 'x' * 200}).name.length, 60);
    expect(WcPeer.fromJson(p.toJson()).universal, 'https://metamask.app.link/');
    expect(
      WcSession.accountsOf({
        'eip155': {
          'accounts': ['eip155:1:$myAddress', 'eip155:1:$myAddress', 'eip155:143:$myAddress', 'solana:abc:def', 'eip155:1:0x12', 'eip155:01:$myAddress', 7],
        },
        'other': 'nothing',
      }),
      ['eip155:1:$myAddress', 'eip155:143:$myAddress'],
    );
    expect(WcSession.accountsOf(null), isEmpty);
    expect(const WcError(4001, 'no').rejected, isTrue);
    expect(const WcError(5002, 'no').rejected, isTrue);
    expect(const WcError(-32000, 'insufficient funds').rejected, isFalse);
  });

  test('a session kept from another key, or past its time, is not read back', () async {
    final w = await connected();
    final kept = jsonDecode(vault.kept!) as Map;
    final session = Map<String, Object?>.of((kept['session'] as Map).cast<String, Object?>());
    expect(WcSession.fromJson(session), isNotNull);
    expect(WcSession.fromJson({...session, 'k': WcCrypto.hex(List.filled(32, 1))}), isNull, reason: 'a topic is its key\'s own');
    expect(WcSession.fromJson({...session, 'a': <String>[]}), isNull);
    vault.kept = jsonEncode({...kept, 'session': {...session, 'e': 1000}});
    final later = make();
    await later.load();
    expect(later.session, isNull);
    expect(w.session, isNotNull);
  });
}
