// Each sign-in stretches the password as the app does (Argon2id, 64 MB), and a test here makes several.
@Timeout(Duration(minutes: 5))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';

import 'account_flow_test.dart' show Device, FakeTexts;
import 'support/hub_pair.dart';

/// A device answered in this process, which also hears what the relay says to its connection unasked: the relay tells
/// an asker "approved" or "refused" on the connection its asking came on, which here is the answer's own way back.
class _Dev extends Device {
  _Dev(super.relayAccounts, super.handles, {super.hasFriends});
  @override
  Future<Map<String, dynamic>> ask(Map<String, Object?> what) async {
    Map<String, Object?>? got;
    await relayAccounts.said(connection, what, (m) => m['dir'] == 'acct-go' ? account.heard(Map<String, dynamic>.from(m)) : got = m);
    if (got!['dir'] == 'err') throw AccountError(got!['err'] as String);
    return Map<String, dynamic>.from(got!);
  }
}

/// A device that speaks to the relay as the app does: its own hub connection, signed in with its key, and the app's
/// HubAccountRelay on it (asked through, and listened to for what the relay says unasked).
class _OverHub extends Device implements AccountTold {
  _OverHub(super.relayAccounts, super.handles, this.memory, {super.hasFriends});
  final MemoryHub memory;
  late final HubCarrier carrier = HubCarrier(url: memory.url, signer: KeysSigner(keys), dial: memory.dial);
  late final HubAccountRelay over = HubAccountRelay(hub: () => carrier);

  Future<void> up() async {
    await carrier.start();
    for (var i = 0; i < 500 && carrier.state.value != CarrierState.up; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(carrier.state.value, CarrierState.up);
  }

  @override
  String get hubId => over.hubId;
  @override
  Future<Map<String, dynamic>> ask(Map<String, Object?> what) => over.ask(what);
  @override
  Stream<Map<String, dynamic>> get told => over.told;
}

/// A password alone no longer joins an account (docs/DEVICE_APPROVAL.md; Matt, 2026-12-11: "Device approval", after
/// the extension's audit found that one password, guessed or known, joined an account with no number as a new device):
/// the new device waits, a device already signed in is asked and approves or refuses, each against the relay's own
/// accounts in this process with approvals on (relay/lib/accounts.dart, GHOST_ACCT_APPROVAL=1).
void main() {
  late FakeTexts texts;
  late Handles handles;
  late Accounts accounts;
  const password = 'correct horse battery';

  setUp(() {
    texts = FakeTexts();
    handles = Handles(texts: texts)..load();
    accounts = Accounts(handles: handles, approval: true);
  });

  /// What the relay says unasked to [d]'s connection reaches its account, as the hub's does (HubAccountRelay.told).
  void hears(Device d) => accounts.came(d.connection, (m) => d.account.heard(Map<String, dynamic>.from(m)));

  Future<Device> made({String name = 'maya', String? number}) async {
    final phone = _Dev(accounts, handles, hasFriends: true);
    await phone.claim(name);
    expect(await phone.account.create(phone.account.draft(), password), isFalse);
    if (number != null) {
      await handles.said(phone.connection, {'dir': 'text', 'p': 'phone', 'handle': number});
      await handles.said(phone.connection, {'dir': 'code', 'p': 'phone', 'handle': number, 'code': texts.sent[number]});
    }
    hears(phone);
    return phone;
  }

  Future<AccountNeedsApproval> asks(Device d, {bool approve = false}) async {
    try {
      await d.account.signInWithPassword('maya', password, approve: approve);
    } on AccountNeedsApproval catch (e) {
      return e;
    }
    fail('signed in with no approval');
  }

  test('a new device with the right password waits; the account\'s device is shown who asks and approves; then it signs in', () async {
    final phone = await made();
    final fresh = _Dev(accounts, handles);
    // A wrong password is said to be wrong, and nothing is shown on the phone.
    await expectLater(fresh.account.signInWithPassword('maya', 'wrong password'), throwsA(isA<AccountError>().having((e) => e.message, 'message', 'That password isn\'t right.')));
    expect(phone.account.asks, isEmpty);

    final waiting = await asks(fresh);
    expect(waiting.online, 1);
    final ask = phone.account.asks.single;
    expect(ask.by, fresh.connection);
    expect(ask.name, fresh.deviceName);
    expect(ask.platform, isNotEmpty);
    // The same code on both screens, and the relay's own.
    expect(ask.code, waiting.code);
    expect(ask.code.replaceAll(' ', ''), Accounts.checkCode(waiting.req, fresh.connection));
    expect(SignInAsk.codeOf('00112233445566778899aabbccddeeff', 'ffeeddccbbaa99887766554433221100'), '296 919');
    // Asked again before any answer: still waiting, and the phone is shown it once.
    expect((await asks(fresh)).req, waiting.req);
    expect(phone.account.asks, hasLength(1));

    final answer = fresh.account.answered(waiting.req);
    await phone.account.answerAsk(ask, true);
    expect(await answer, isTrue);
    expect(phone.account.asks, isEmpty, reason: 'answered: the prompt is gone');

    final restore = await fresh.account.signInWithPassword('maya', password);
    expect(await fresh.account.finish(restore), isTrue);
    expect(fresh.keys.id, phone.keys.id, reason: 'the account\'s identity');
    expect((await fresh.account.devices()).length, 2);
  });

  test('refused on the account\'s device: the new one is told, and the password gets it nothing', () async {
    final phone = await made();
    final fresh = _Dev(accounts, handles);
    final waiting = await asks(fresh);
    await phone.account.answerAsk(phone.account.asks.single, false);
    expect(await fresh.account.answered(waiting.req), isFalse);
    await expectLater(fresh.account.signInWithPassword('maya', password), throwsA(isA<AccountError>().having((e) => e.message, 'message', Accounts.refusedWords)));
    expect(phone.account.asks, isEmpty, reason: 'and it is not shown to the phone again');
  });

  test('an approval is for the device it names: another with the password, asking at the same moment, still waits', () async {
    final phone = await made();
    final fresh = _Dev(accounts, handles), other = _Dev(accounts, handles);
    final mine = await asks(fresh);
    final theirs = await asks(other);
    expect(phone.account.asks, hasLength(2));
    // The codes tell the two apart.
    expect(mine.code, isNot(theirs.code));
    await phone.account.answerAsk(phone.account.asks.firstWhere((a) => a.code == mine.code), true);
    expect(await fresh.account.answered(mine.req), isTrue);
    expect(await other.account.answered(theirs.req, within: const Duration(milliseconds: 50)), isNull);
    await expectLater(other.account.signInWithPassword('maya', password), throwsA(isA<AccountNeedsApproval>()));
    expect((await fresh.account.signInWithPassword('maya', password)).address, phone.account.address);
  });

  test('nobody answers: the wait ends with nothing said either way', () async {
    await made();
    final fresh = _Dev(accounts, handles);
    final waiting = await asks(fresh);
    expect(await fresh.account.answered(waiting.req, within: const Duration(milliseconds: 50)), isNull);
  });

  test('a verified number: the code as before, or a device\'s approval in its place where that is asked for', () async {
    final phone = await made(number: '+14155550100');
    final fresh = _Dev(accounts, handles);
    // Asked plainly: a code is needed, and the relay says a device could approve instead.
    await expectLater(fresh.account.signInWithPassword('maya', password), throwsA(isA<AccountNeedsCode>().having((e) => e.approves, 'approves', isTrue)));
    expect(phone.account.asks, isEmpty);
    // A device's approval instead: nothing says how many devices heard (or whether the password was right).
    final waiting = await asks(fresh, approve: true);
    expect(waiting.online, isNull);
    await phone.account.answerAsk(phone.account.asks.single, true);
    expect(await fresh.account.answered(waiting.req), isTrue);
    expect((await fresh.account.signInWithPassword('maya', password, approve: true)).address, phone.account.address);
    // And the code still signs in by itself, with no device asked.
    final second = _Dev(accounts, handles);
    await second.account.textCode('maya', '+14155550100');
    expect((await second.account.signInWithPassword('maya', password, number: '+14155550100', code: texts.sent['+14155550100'])).address, phone.account.address);
    expect(phone.account.asks, isEmpty);
  });

  test('a wrong password on an account with a number, asked to wait for a device: it waits like a right one, and no device is asked', () async {
    final phone = await made(number: '+14155550100');
    final fresh = _Dev(accounts, handles);
    await expectLater(fresh.account.signInWithPassword('maya', 'wrong password', approve: true), throwsA(isA<AccountNeedsApproval>()));
    expect(phone.account.asks, isEmpty);
  });

  test('only this device\'s own account\'s sign-ins are shown, a stale one is not, and one answered elsewhere comes down', () async {
    final phone = await made();
    final mine = phone.account.address!.toLowerCase();
    final now = DateTime.now().millisecondsSinceEpoch;
    phone.account.heard({'dir': 'acct-ask', 'a': '0x${'11' * 20}', 'req': 'aa' * 16, 'by': 'bb' * 16, 'n': 'x', 'p': 'ios', 'at': now});
    phone.account.heard({'dir': 'acct-ask', 'a': mine, 'req': 'cc' * 16, 'by': 'bb' * 16, 'n': 'x', 'p': 'ios', 'at': now - const Duration(minutes: 11).inMilliseconds});
    expect(phone.account.asks, isEmpty);
    phone.account.heard({'dir': 'acct-ask', 'a': mine, 'req': 'dd' * 16, 'by': 'bb' * 16, 'n': 'Pixel', 'p': 'android', 'at': now});
    expect(phone.account.asks.single.name, 'Pixel');
    phone.account.heard({'dir': 'acct-ask', 'a': mine, 'req': 'dd' * 16, 'done': 'approved'});
    expect(phone.account.asks, isEmpty);
    // A device that is signed in to nothing is shown nothing.
    final loose = _Dev(accounts, handles);
    loose.account.heard({'dir': 'acct-ask', 'a': mine, 'req': 'ee' * 16, 'by': 'bb' * 16, 'n': 'x', 'p': 'ios', 'at': now});
    expect(loose.account.asks, isEmpty);
  });

  test('no device left on the account: the password is told when it will sign in, the words sign in now, and a device shown the wait can refuse it', () async {
    final phone = await made();
    final words = (await phone.account.revealWords(password));
    await phone.account.removeDevice(phone.account.device);
    final fresh = _Dev(accounts, handles);
    final before = DateTime.now();
    late AccountMustWait wait;
    try {
      await fresh.account.signInWithPassword('maya', password);
      fail('signed in with nobody asked and no wait');
    } on AccountMustWait catch (e) {
      wait = e;
    }
    expect(wait.until.difference(before).inHours, inInclusiveRange(71, 72));
    // Still connected under the account's identity, the phone was told, with when the password is let in.
    final ask = phone.account.asks.single;
    expect([ask.by, ask.until], [fresh.connection, wait.until]);
    await phone.account.answerAsk(ask, false);
    await expectLater(fresh.account.signInWithPassword('maya', password), throwsA(isA<AccountError>().having((e) => e.message, 'message', Accounts.refusedWords)));
    expect((await fresh.account.signInWithWords(words)).address, phone.account.address);
  });

  test('over the app\'s own hub connection: the relay\'s word of a sign-in waiting reaches the device, its signed answer is taken, and the asker hears', () async {
    final memory = MemoryHub(Hub(handles: handles, accounts: accounts));
    final phone = _OverHub(accounts, handles, memory, hasFriends: true), fresh = _OverHub(accounts, handles, memory);
    addTearDown(() async {
      await phone.carrier.stop();
      await fresh.carrier.stop();
    });
    // The username first, said to the handles as the other tests' devices say it; then each on its hub connection.
    await phone.claim('maya');
    await phone.up();
    await fresh.up();
    expect(await phone.account.create(phone.account.draft(), password), isFalse);
    phone.account.hearRelay();

    final waiting = await asks(fresh);
    for (var i = 0; i < 500 && phone.account.asks.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final ask = phone.account.asks.single;
    expect([ask.by, ask.code], [fresh.hubId, waiting.code]);
    final answer = fresh.account.answered(waiting.req);
    await phone.account.answerAsk(ask, true);
    expect(await answer, isTrue);
    expect((await fresh.account.signInWithPassword('maya', password)).address, phone.account.address);
  });
}
