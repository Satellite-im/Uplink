import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/wallet/chains.dart';
import 'package:ghost_messaging/wallet/pay_card.dart';
import 'package:ghost_messaging/wallet/payments.dart';
import 'package:ghost_messaging/wallet/rpc.dart';

import 'support/wallet_harness.dart';

/// The Wallet plugin's arithmetic and its words (lib/wallet/chains.dart, pay_card.dart, payments.dart): coins as whole
/// numbers, addresses with their checksums, the three cards as messages, and when a payment card is true.
void main() {
  group('coins', () {
    test('what is typed becomes a whole number of the smallest unit, exactly', () {
      expect(parseCoins('0.05'), BigInt.parse('50000000000000000'));
      expect(parseCoins('1'), BigInt.parse('1000000000000000000'));
      expect(parseCoins('0.1'), BigInt.parse('100000000000000000'), reason: 'a tenth, which no double is');
      expect(parseCoins('.5'), BigInt.parse('500000000000000000'));
      expect(parseCoins('5.'), BigInt.parse('5000000000000000000'));
      expect(parseCoins('0,25'), BigInt.parse('250000000000000000'), reason: 'a keyboard with only a comma');
      expect(parseCoins(' 12.000000000000000001 '), BigInt.parse('12000000000000000001'));
      expect(parseCoins('0'), BigInt.zero);
      expect(parseCoins('007'), BigInt.parse('7000000000000000000'));
    });

    test('anything that is not plainly an amount is none', () {
      for (final bad in ['', ' ', '.', ',', '1.2.3', '1,000.5', '-1', '+1', '1e18', '0x10', 'one', '1 000', '0.0000000000000000001', '١']) {
        expect(parseCoins(bad), isNull, reason: bad);
      }
    });

    test('an amount is written back exactly, and reads back to itself', () {
      expect(coinsWords(BigInt.parse('50000000000000000')), '0.05');
      expect(coinsWords(BigInt.parse('1000000000000000000')), '1');
      expect(coinsWords(BigInt.one), '0.000000000000000001');
      expect(coinsWords(BigInt.zero), '0');
      expect(coinsWords(BigInt.parse('123456789000000000000000')), '123456.789');
      for (final typed in ['0.05', '1', '123456.789', '0.000000000000000001', '98765432109876543210.123456789012345678']) {
        expect(coinsWords(parseCoins(typed)!), typed);
      }
      expect(coinsOf(parseCoins('0.05')!, WalletChain.monad), '0.05 MON');
      expect(coinsAbout(BigInt.parse('123456789012345678')), '0.1234', reason: 'cut, never rounded up');
      expect(coinsAbout(BigInt.parse('1999999999999999999')), '1.9999');
      expect(coinsAbout(BigInt.parse('2000000000000000000')), '2');
    });

    test('numbers as a chain writes them', () {
      expect(hexQuantity(BigInt.parse('50000000000000000')), '0xb1a2bc2ec50000');
      expect(hexQuantity(BigInt.zero), '0x0');
      expect(quantityOf('0xb1a2bc2ec50000'), BigInt.parse('50000000000000000'));
      expect(quantityOf('0x'), isNull);
      expect(quantityOf('12'), isNull);
      expect(quantityOf(12), isNull);
    });
  });

  group('the chains', () {
    test('Ethereum is chain 1 and Monad chain 143, each with its coin and somewhere to look a transfer up', () {
      expect((WalletChain.ethereum.id, WalletChain.ethereum.symbol, WalletChain.ethereum.caip), (1, 'ETH', 'eip155:1'));
      expect((WalletChain.monad.id, WalletChain.monad.symbol, WalletChain.monad.caip), (143, 'MON', 'eip155:143'));
      expect(WalletChain.ethereum.txPage(txHash(1)), 'https://etherscan.io/tx/${txHash(1)}');
      expect(WalletChain.monad.txPage(txHash(1)), 'https://monadscan.com/tx/${txHash(1)}');
      expect(WalletChain.ofCaip('eip155:143'), WalletChain.monad);
      expect(WalletChain.ofCaip('eip155:10143'), isNull, reason: 'Monad\'s test network is not Monad');
      expect(WalletChain.of(137), isNull);
      for (final c in WalletChain.all) {
        expect(c.rpc, isNotEmpty);
        expect(c.rpc, everyElement(startsWith('https://')));
      }
      expect(WalletChain.monad.limitIsCharged, isTrue);
      expect(WalletChain.ethereum.limitIsCharged, isFalse);
    });
  });

  group('addresses', () {
    // EIP-55's own examples.
    const examples = ['0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed', '0xfB6916095ca1df60bB79Ce92cE3Ea74c37c5d359', '0xdbF03B407c01E7cD3CBea99509d93f8DDDC8C6FB', '0xD1220A0cf47c7B9Be7A2E6BA89F429762e7b9aDb'];

    test('the checksum is EIP-55\'s', () {
      for (final a in examples) {
        expect(EthAddress.checksummed(a.toLowerCase()), a);
        expect(EthAddress.tidy(a), a);
        expect(EthAddress.tidy(a.toLowerCase()), a, reason: 'written in one case it carries no checksum');
        expect(EthAddress.tidy('0x${a.substring(2).toUpperCase()}'), a);
      }
    });

    test('a wrong capital, a wrong length or anything else is no address', () {
      expect(EthAddress.tidy('0x5aaeb6053F3E94C9b9A09f33669435E7Ef1BeAed'), isNull);
      expect(EthAddress.tidy('0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAe'), isNull);
      expect(EthAddress.tidy('5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAed'), isNull);
      expect(EthAddress.tidy('0x5aAeb6053F3E94C9b9A09f33669435E7Ef1BeAeg'), isNull);
      expect(EthAddress.tidy('maya.eth'), isNull);
      expect(EthAddress.same(examples[0], examples[0].toLowerCase()), isTrue);
      expect(EthAddress.short(examples[0]), '0x5aAe…eAed');
      expect(EthAddress.hash(txHash(3).toUpperCase().replaceFirst('0X', '0x')), txHash(3));
      expect(EthAddress.hash('0x1234'), isNull);
    });
  });

  group('the cards, as words', () {
    final paid = WalletPayment(chain: WalletChain.ethereum, value: parseCoins('0.05')!, to: mayaAddress, tx: txHash(7));

    test('a payment reads as a sentence, and reads back as itself', () {
      expect(paid.words, 'I sent you 0.05 ETH on Ethereum.\nWallet payment: {"c":1,"to":"$mayaAddress","tx":"${txHash(7)}","v":"50000000000000000"}');
      final back = WalletPayment.of(paid.words)!;
      expect((back.chain, back.value, back.to, back.tx, back.note), (WalletChain.ethereum, paid.value, mayaAddress, txHash(7), ''));
      final noted = WalletPayment(chain: WalletChain.monad, value: parseCoins('12')!, to: mayaAddress, tx: txHash(2), note: '  for   the pizza ');
      expect(noted.words.split('\n'), ['I sent you 12 MON on Monad.', 'for the pizza', startsWith('Wallet payment: ')]);
      expect(WalletPayment.of(noted.words)!.note, 'for the pizza');
      expect(WalletPayment.of(noted.words)!.chain, WalletChain.monad);
      expect(walletPreview(noted.words), 'I sent you 12 MON on Monad.\nfor the pizza');
      expect(walletPreview(paid.words), 'I sent you 0.05 ETH on Ethereum.');
      expect(walletPreview('I sent you the photos yesterday'), 'I sent you the photos yesterday');
    });

    test('words that only look like a payment are words', () {
      String with_(String first, Map<String, Object?> j) => '$first\nWallet payment: ${jsonEncode(j)}';
      final j = {'c': 1, 'to': mayaAddress, 'tx': txHash(7), 'v': '50000000000000000'};
      expect(WalletPayment.of(with_('I sent you 0.05 ETH on Ethereum.', j)), isNotNull);
      // The line a person reads says more, or something else, than the line the app reads.
      expect(WalletPayment.of(with_('I sent you 5 ETH on Ethereum.', j)), isNull);
      expect(WalletPayment.of(with_('I sent you 0.05 MON on Monad.', j)), isNull);
      expect(WalletPayment.of(with_('I sent you 0.05 ETH on Monad.', j)), isNull);
      expect(WalletPayment.of(with_('I sent you 0.05 ETH on Ethereum.', {...j, 'c': 137})), isNull, reason: 'a chain this build doesn\'t know');
      expect(WalletPayment.of(with_('I sent you 0.05 ETH on Ethereum.', {...j, 'to': mayaAddress.toLowerCase()})), isNull);
      expect(WalletPayment.of(with_('I sent you 0.05 ETH on Ethereum.', {...j, 'tx': '0x12'})), isNull);
      expect(WalletPayment.of(with_('I sent you 0 ETH on Ethereum.', {...j, 'v': '0'})), isNull);
      expect(WalletPayment.of(with_('I sent you 0.05 ETH on Ethereum.', {...j, 'extra': 1})), isNull);
      expect(WalletPayment.of('${paid.words}\nand more'), isNull);
      expect(WalletPayment.of('Look: ${paid.words}'), isNull);
      expect(WalletPayment.of('I sent you 0.05 ETH on Ethereum.'), isNull);
      expect(WalletPayment.of('I sent you 0.05 ETH on Ethereum.\n${'x' * 81}\nWallet payment: ${jsonEncode(j)}'), isNull);
      expect(WalletPayment.of('I sent you 0.05 ETH on Ethereum.\nWallet payment: not json'), isNull);
    });

    test('an address card names the address and the chains it is good on', () {
      const card = WalletAddress(address: mayaAddress, chains: [1, 143]);
      expect(card.words, 'My wallet address is $mayaAddress.\nWallet address: {"a":"$mayaAddress","c":[1,143]}');
      expect(WalletAddress.of(card.words), card);
      expect(card.chainWords, 'Ethereum and Monad');
      expect(card.goodOn(WalletChain.monad), isTrue);
      const one = WalletAddress(address: mayaAddress, chains: [143]);
      expect(WalletAddress.of(one.words)!.goodOn(WalletChain.ethereum), isFalse);
      expect(walletPreview(card.words), 'My wallet address is $mayaAddress.');
      // Not an address, an address written for another, a chain unknown here, no chain, the nobody address.
      expect(WalletAddress.of('My wallet address is $mayaAddress.\nWallet address: {"a":"$myAddress","c":[1]}'), isNull);
      expect(WalletAddress.of('My wallet address is $mayaAddress.\nWallet address: {"a":"$mayaAddress","c":[1,137]}'), isNull);
      expect(WalletAddress.of('My wallet address is $mayaAddress.\nWallet address: {"a":"$mayaAddress","c":[]}'), isNull);
      expect(WalletAddress.of('My wallet address is ${mayaAddress.toLowerCase()}.\nWallet address: {"a":"${mayaAddress.toLowerCase()}","c":[1]}'), isNull);
      expect(WalletAddress.of(const WalletAddress(address: EthAddress.zero, chains: [1]).words), isNull);
      expect(WalletAddress.of('My wallet address is $mayaAddress.'), isNull);
    });

    test('asking for an address is one fixed message', () {
      expect(const WalletAsk().words, 'What\'s your wallet address? I\'d like to send you some coins.\nWallet ask: 1');
      expect(WalletAsk.of(const WalletAsk().words), isNotNull);
      expect(WalletAsk.of('What\'s your wallet address?'), isNull);
      expect(walletPreview(const WalletAsk().words), WalletAsk.line);
      expect(walletCardLike(const WalletAsk().words), isTrue);
      expect(walletCardLike('hello'), isFalse);
    });
  });

  group('a payment card against the chain', () {
    late FakeChain chain;
    late Payments payments;
    late DateTime now;
    final card = WalletPayment(chain: WalletChain.ethereum, value: parseCoins('0.05')!, to: mayaAddress, tx: txHash(7));

    setUp(() {
      chain = FakeChain(WalletChain.ethereum);
      now = DateTime(2026, 11, 28, 12);
      payments = Payments(now: () => now, rpc: (_) => chain.rpc);
    });

    test('unknown until asked; confirmed once the transfer is in a block with two more on it', () async {
      expect(payments.stateOf(card), PaymentState.unknown);
      chain.put(card.tx, to: mayaAddress, value: card.value, block: 1000);
      chain.head = 1000;
      expect(await payments.check(card), PaymentState.pending, reason: 'in the newest block: it could still be taken back');
      now = now.add(const Duration(seconds: 5));
      chain.head = 1001;
      expect(await payments.check(card), PaymentState.pending);
      now = now.add(const Duration(seconds: 5));
      chain.head = 1002;
      expect(await payments.check(card), PaymentState.confirmed);
      expect(payments.settled(card), isTrue);
      // Never asked about again.
      final asked = chain.asked.length;
      now = now.add(const Duration(hours: 1));
      expect(await payments.check(card), PaymentState.confirmed);
      expect(chain.asked.length, asked);
    });

    test('Monad wants three blocks on a transfer, which is about a second there', () async {
      final mon = WalletPayment(chain: WalletChain.monad, value: BigInt.one, to: mayaAddress, tx: txHash(2));
      chain.put(mon.tx, to: mayaAddress, value: BigInt.one, block: 500);
      chain.head = 502;
      expect(await payments.check(mon), PaymentState.pending);
      now = now.add(const Duration(seconds: 5));
      chain.head = 503;
      expect(await payments.check(mon), PaymentState.confirmed);
    });

    test('sent and in no block yet is pending; not found at all is pending, then missing after ten minutes', () async {
      expect(await payments.check(card), PaymentState.pending);
      chain.put(card.tx, to: mayaAddress, value: card.value);
      now = now.add(const Duration(seconds: 5));
      expect(await payments.check(card), PaymentState.pending);
      final other = WalletPayment(chain: WalletChain.ethereum, value: BigInt.one, to: mayaAddress, tx: txHash(9));
      expect(await payments.check(other), PaymentState.pending);
      now = now.add(const Duration(minutes: 11));
      expect(await payments.check(other), PaymentState.missing);
      // Still asked now and then: a transfer that turns up later is found.
      chain.put(other.tx, to: mayaAddress, value: BigInt.one, block: 10);
      now = now.add(const Duration(minutes: 6));
      expect(await payments.check(other), PaymentState.confirmed);
    });

    test('a transfer that failed, went elsewhere or carried other coins is not a payment', () async {
      chain.put(card.tx, to: mayaAddress, value: card.value, block: 10, ok: false);
      expect(await payments.check(card), PaymentState.failed);
      final elsewhere = WalletPayment(chain: WalletChain.ethereum, value: card.value, to: mayaAddress, tx: txHash(1));
      chain.put(elsewhere.tx, to: myAddress, value: card.value, block: 10);
      expect(await payments.check(elsewhere), PaymentState.unmatched);
      final less = WalletPayment(chain: WalletChain.ethereum, value: card.value, to: mayaAddress, tx: txHash(2));
      chain.put(less.tx, to: mayaAddress, value: BigInt.one, block: 10);
      expect(await payments.check(less), PaymentState.unmatched);
      final made = WalletPayment(chain: WalletChain.ethereum, value: card.value, to: mayaAddress, tx: txHash(3));
      chain.put(made.tx, to: null, value: card.value, block: 10);
      expect(await payments.check(made), PaymentState.unmatched);
      // The same hash under an honest card is its own claim, judged on its own.
      final honest = WalletPayment(chain: WalletChain.ethereum, value: BigInt.one, to: mayaAddress, tx: txHash(2));
      expect(await payments.check(honest), PaymentState.confirmed);
      expect(payments.stateOf(less), PaymentState.unmatched);
    });

    test('a smart account\'s payment is found inside its calls (MetaMask on Monad)', () async {
      final smart = WalletPayment(chain: WalletChain.ethereum, value: card.value, to: mayaAddress, tx: txHash(4));
      chain.putSmart(smart.tx, to: mayaAddress, value: card.value, block: 10);
      expect(await payments.check(smart), PaymentState.confirmed);
      // Inside calls that say something else, or that failed, are no payment.
      final less = WalletPayment(chain: WalletChain.ethereum, value: card.value, to: mayaAddress, tx: txHash(5));
      chain.putSmart(less.tx, to: mayaAddress, value: BigInt.one, block: 10);
      expect(await payments.check(less), PaymentState.unmatched);
      final elsewhere = WalletPayment(chain: WalletChain.ethereum, value: card.value, to: mayaAddress, tx: txHash(6));
      chain.putSmart(elsewhere.tx, to: myAddress, value: card.value, block: 10);
      expect(await payments.check(elsewhere), PaymentState.unmatched);
      final undone = WalletPayment(chain: WalletChain.ethereum, value: card.value, to: mayaAddress, tx: txHash(7));
      chain.putSmart(undone.tx, to: mayaAddress, value: card.value, block: 10, failed: true);
      expect(await payments.check(undone), PaymentState.unmatched);
      // A chain with no tracer can't say: unmatched, as before.
      final untraced = WalletPayment(chain: WalletChain.ethereum, value: card.value, to: mayaAddress, tx: txHash(8));
      chain.putSmart(untraced.tx, to: mayaAddress, value: card.value, block: 10);
      chain.traces.remove(untraced.tx);
      expect(await payments.check(untraced), PaymentState.unmatched);
    });

    test('a chain that can\'t be reached leaves a card as it was, and is asked again', () async {
      chain.down = true;
      expect(await payments.check(card), PaymentState.unknown);
      chain.down = false;
      chain.put(card.tx, to: mayaAddress, value: card.value, block: 10);
      now = now.add(const Duration(seconds: 5));
      expect(await payments.check(card), PaymentState.confirmed);
    });

    test('a card just asked about is not asked about again at once', () async {
      await payments.check(card);
      final asked = chain.asked.length;
      await payments.check(card);
      expect(chain.asked.length, asked);
      now = now.add(const Duration(seconds: 5));
      await payments.check(card);
      expect(chain.asked.length, greaterThan(asked));
      expect(payments.againAfter(card), const Duration(seconds: 4));
      now = now.add(const Duration(minutes: 2));
      expect(payments.againAfter(card), const Duration(seconds: 30));
    });

    test('what is confirmed is kept with the app\'s choices, for the next time the app is opened', () async {
      final app = AppState();
      payments.attach(app);
      chain.put(card.tx, to: mayaAddress, value: card.value, block: 10);
      expect(await payments.check(card), PaymentState.confirmed);
      expect(jsonDecode(app.choice('wallet_paid', '[]')), [card.claim]);
      final later = Payments(app: app, rpc: (_) => throw StateError('not asked'));
      expect(later.stateOf(card), PaymentState.confirmed);
    });

    test('the next server is asked where one fails', () async {
      var calls = 0;
      final rpc = ChainRpc(WalletChain.ethereum, post: (url, body) async {
        calls++;
        if (url.host == Uri.parse(WalletChain.ethereum.rpc.first).host) return (status: 429, body: 'slow down');
        return chain.post(url, body);
      });
      expect(await rpc.head(), 1000);
      expect(calls, 2);
      // The one that answered is asked first from then on.
      expect(await rpc.head(), 1000);
      expect(calls, 3);
      final dead = ChainRpc(WalletChain.ethereum, post: (url, body) async => throw StateError('no route'));
      await expectLater(dead.head(), throwsA(isA<RpcError>()));
    });
  });

  group('the book of addresses', () {
    test('a friend\'s address is the newest they shared, kept by their id', () {
      final app = AppState();
      final book = WalletBook(app: app);
      expect(book.of('maya'), isNull);
      book.learn('maya', const WalletAddress(address: mayaAddress, chains: [1]), 200);
      expect(book.of('maya')!.card.address, mayaAddress);
      // An older card drawn later changes nothing; a newer one does.
      book.learn('maya', const WalletAddress(address: myAddress, chains: [1]), 100);
      expect(book.of('maya')!.card.address, mayaAddress);
      book.learn('maya', const WalletAddress(address: mayaAddress, chains: [1, 143]), 300);
      expect(book.of('maya')!.card.chains, [1, 143]);
      book.learn('', const WalletAddress(address: mayaAddress, chains: [1]), 400);
      final later = WalletBook(app: app);
      expect(later.of('maya')!.card, const WalletAddress(address: mayaAddress, chains: [1, 143]));
      expect(later.of('maya')!.at, 300);
      expect(later.of(''), isNull);
    });

    test('this account\'s own shared addresses are remembered', () {
      final app = AppState();
      final book = WalletBook(app: app);
      expect(book.isMine(myAddress), isFalse);
      book.shared(myAddress);
      book.shared(myAddress.toLowerCase());
      expect(book.isMine(myAddress.toLowerCase()), isTrue);
      expect(jsonDecode(app.choice('wallet_mine', '[]')), [myAddress]);
      expect(WalletBook(app: app).isMine(myAddress), isTrue);
    });
  });
}
