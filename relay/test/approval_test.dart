import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/hub.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

import 'accounts_test.dart' show FakeTexts, Who, pwBlob, right;

/// A sign-in by password approved by a device already signed in (accounts.dart, `approval`; the app's
/// docs/DEVICE_APPROVAL.md; Matt, 2026-12-11: "Device approval", after the extension's audit found that one password,
/// guessed or known, joined an account with no number as a new device). The blob is handed over only after a texted
/// code, as before, or once a connection under the account's identity has signed an approval naming the asking
/// identity.
final _rnd = Random(11);
List<int> _bytes(int n) => [for (var i = 0; i < n; i++) _rnd.nextInt(256)];
List<int> _unhex(String s) => [for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)];
final wrong = hexOf(sha256(utf8.encode('proof|wrong')));

/// What a device of [w]'s account says to answer the request [req] of the asking identity [by].
Map<String, Object?> answer(Who w, String req, String by, bool ok, {DateTime? at, List<int>? signedWith, String? signedFor, bool? signedAs}) {
  final t = (at ?? DateTime.now()).millisecondsSinceEpoch;
  final text = Accounts.approveText(w.address, req, signedFor ?? by, signedAs ?? ok, t);
  return {'dir': 'acct-answer', 'a': w.address, 'req': req, 'by': by, 'ok': ok, 'at': t, 'sig': base64Encode(P256.sign(signedWith ?? w.identity, utf8.encode(text), _bytes(32)))};
}

void main() {
  late Directory dir;
  late FakeTexts texts;
  late Handles handles;
  late Accounts accounts;
  late DateTime clock;
  late Map<String, List<Map<String, Object?>>> heard;
  final tells = <String, void Function(Map<String, Object?>)>{};

  void Function(Map<String, Object?>) tellOf(String id) => tells[id] ??= (m) => (heard[id] ??= []).add(m);
  Map<String, Object?> last(String id) => heard[id]!.last;
  Future<Map<String, Object?>> ask(String id, Map<String, Object?> what) async {
    await accounts.said(id, what, tellOf(id));
    return last(id);
  }

  /// What a device of the account heard, on a connection of its own under the account's identity.
  List<Map<String, Object?>> deviceOf(Who w) {
    final got = <Map<String, Object?>>[];
    accounts.came(w.id, got.add);
    return got;
  }

  /// An account with the username [name], one device listed, and a number where [number] is given.
  Future<Who> account(String name, {String? number, bool listed = true}) async {
    final w = Who();
    heard[w.id] ??= [];
    handles.came(w.id, tellOf(w.id), key: w.key);
    await handles.said(w.id, {'dir': 'claim', 'name': name});
    if (number != null) {
      await handles.said(w.id, {'dir': 'text', 'p': 'phone', 'handle': number});
      await handles.said(w.id, {'dir': 'code', 'p': 'phone', 'handle': number, 'code': texts.sent[Handles.tidyNumber(number)]});
      expect(last(w.id), containsPair('dir', 'linked'));
    }
    expect(await ask(w.id, w.put(w.id)), containsPair('ok', true));
    if (listed) expect(await ask(w.id, w.signed('acct-devices', 'devices', w.id, {'add': {'d': 'ab' * 16, 'n': 'Maya\'s phone', 'p': 'android'}})), containsPair('dir', 'acct-devices'));
    return w;
  }

  void start({bool approval = true}) {
    handles = Handles(dataDir: dir, texts: texts)..load();
    accounts = Accounts(dataDir: dir, handles: handles, approval: approval, now: () => clock, random: Random(3))..load();
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('approval');
    texts = FakeTexts();
    heard = {};
    tells.clear();
    clock = DateTime.now();
    start();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('off (as every relay is until it is turned on): the password alone is handed the blob, and nothing asks or answers', () async {
    start(approval: false);
    final maya = await account('maya');
    final phone = deviceOf(maya);
    final fresh = Who();
    expect(await ask(fresh.id, {'dir': 'acct-find', 'name': 'maya'}), isNot(contains('approve')));
    expect((await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['blob'], pwBlob('PW'));
    expect(phone, isEmpty);
    expect(await ask(maya.id, answer(maya, 'aa' * 16, fresh.id, true)), containsPair('err', contains('doesn\'t ask devices')));
  });

  test('no number: the right password waits, the account\'s devices are told who asks, and no blob is handed over', () async {
    final maya = await account('maya');
    final phone = deviceOf(maya), laptop = deviceOf(maya);
    final fresh = Who();
    expect(await ask(fresh.id, {'dir': 'acct-find', 'name': 'maya'}), containsPair('approve', true));
    // A wrong password is said to be wrong, as ever, and tells no device.
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': wrong, 'wait': true}), containsPair('err', 'That password isn\'t right.'));
    expect(phone, isEmpty);
    final got = await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true, 'ask': {'n': 'Pixel 9', 'p': 'android'}});
    expect(got, {'dir': 'acct-get', 'name': 'maya', 'wait': true, 'req': hasLength(32), 'online': 2});
    final req = got['req'] as String;
    for (final device in [phone, laptop]) {
      expect(device, [
        {'dir': 'acct-ask', 'a': maya.address.toLowerCase(), 'req': req, 'by': fresh.id, 'n': 'Pixel 9', 'p': 'android', 'at': clock.millisecondsSinceEpoch},
      ]);
    }
    // Asked again: the same request, and the devices are not told twice.
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), containsPair('req', req));
    expect(phone, hasLength(1));
    // The same six digits on both screens.
    expect(Accounts.checkCode(req, fresh.id), matches(RegExp(r'^\d{6}$')));
    expect(Accounts.checkCode(req, Who().id), isNot(Accounts.checkCode(req, fresh.id)));
    // The same as the app and the extension make (their tests hold this one too).
    expect(Accounts.checkCode('00112233445566778899aabbccddeeff', 'ffeeddccbbaa99887766554433221100'), '296919');
  });

  test('approved by a device: the asker is told, the blob is handed to it once, and to nobody else', () async {
    final maya = await account('maya');
    final phone = deviceOf(maya), laptop = deviceOf(maya);
    final fresh = Who(), other = Who();
    final req = (await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['req'] as String;
    expect(await ask(maya.id, answer(maya, req, fresh.id, true)), {'dir': 'acct-answer', 'a': maya.address.toLowerCase(), 'req': req, 'ok': true});
    expect(heard[fresh.id], contains(equals({'dir': 'acct-go', 'req': req, 'ok': true})));
    // The prompt comes down on every device.
    expect(phone.last, {'dir': 'acct-ask', 'a': maya.address.toLowerCase(), 'req': req, 'done': 'approved'});
    expect(laptop.last, phone.last);
    // Someone else with the password, at the same moment: not let in by it.
    expect(await ask(other.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), allOf(containsPair('wait', true), isNot(contains('blob'))));
    // The approval is not the password: a wrong one is still wrong.
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': wrong, 'wait': true}), containsPair('err', 'That password isn\'t right.'));
    final got = await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true});
    expect(got['blob'], pwBlob('PW'));
    expect(got['a'], maya.address.toLowerCase());
    // Once: asked again, it waits again.
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), containsPair('wait', true));
  });

  test('an approval lasts ten minutes', () async {
    final maya = await account('maya');
    final fresh = Who();
    final req = (await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['req'] as String;
    expect(await ask(maya.id, answer(maya, req, fresh.id, true, at: clock)), containsPair('ok', true));
    clock = clock.add(const Duration(minutes: 11));
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), allOf(containsPair('wait', true), isNot(contains('blob'))));
  });

  test('refused by a device: the asker is told, gets nothing, and is not shown to the devices again for an hour', () async {
    final maya = await account('maya');
    final phone = deviceOf(maya);
    final fresh = Who();
    final req = (await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['req'] as String;
    expect(await ask(maya.id, answer(maya, req, fresh.id, false, at: clock)), containsPair('ok', false));
    expect(heard[fresh.id], contains(equals({'dir': 'acct-go', 'req': req, 'ok': false})));
    expect(phone.last, containsPair('done', 'refused'));
    final told = phone.length;
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), containsPair('err', Accounts.refusedWords));
    expect(phone, hasLength(told));
    clock = clock.add(const Duration(minutes: 61));
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), containsPair('wait', true));
    expect(phone, hasLength(told + 1));
  });

  test('an answer is taken only from the account\'s identity, signed by it, for the request and the asker it names', () async {
    final maya = await account('maya');
    final sam = await account('sam');
    final fresh = Who(), other = Who();
    final req = (await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['req'] as String;
    final otherReq = (await ask(other.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['req'] as String;
    String? err(Map<String, Object?> m) => m['dir'] == 'err' ? m['err'] as String : null;
    // Said by the asker itself, or by another account's identity.
    expect(err(await ask(fresh.id, answer(maya, req, fresh.id, true))), 'That is not this device\'s account.');
    expect(err(await ask(sam.id, answer(maya, req, fresh.id, true))), 'That is not this device\'s account.');
    // Signed with another key (the asker's own, another account's).
    expect(err(await ask(maya.id, answer(maya, req, fresh.id, true, signedWith: fresh.identity))), contains('not signed'));
    expect(err(await ask(maya.id, answer(maya, req, fresh.id, true, signedWith: sam.identity))), contains('not signed'));
    // An approval the account signed for one asker, said again for another (a relay on the way, or anyone who saw
    // it): the asking identity is in what was signed.
    expect(err(await ask(maya.id, answer(maya, otherReq, other.id, true, signedFor: fresh.id))), contains('not signed'));
    expect(err(await ask(maya.id, answer(maya, req, other.id, true))), 'That sign-in is no longer waiting.');
    // A refusal turned into an approval on the way.
    expect(err(await ask(maya.id, answer(maya, req, fresh.id, true, signedAs: false))), contains('not signed'));
    // A request that never was, a time too far off, and things that are no answer.
    expect(err(await ask(maya.id, answer(maya, 'ee' * 16, fresh.id, true))), 'That sign-in is no longer waiting.');
    expect(err(await ask(maya.id, answer(maya, req, fresh.id, true, at: clock.subtract(const Duration(minutes: 11))))), contains('clock'));
    expect(err(await ask(maya.id, {'dir': 'acct-answer', 'a': maya.address, 'req': req, 'by': fresh.id, 'ok': 'yes', 'at': 1, 'sig': 'x'})), 'That is not an answer.');
    // None of it let anyone in.
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), allOf(containsPair('wait', true), isNot(contains('blob'))));
    // The real one is taken once: said again (replayed), it names nothing that waits.
    final real = answer(maya, req, fresh.id, true, at: clock);
    expect(await ask(maya.id, real), containsPair('ok', true));
    expect((await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['blob'], pwBlob('PW'));
    expect(err(await ask(maya.id, real)), 'That sign-in is no longer waiting.');
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), allOf(containsPair('wait', true), isNot(contains('blob'))));
  });

  test('an app from before approvals: told in words to approve and try again, and its next try after the approval is handed the blob', () async {
    final maya = await account('maya');
    final phone = deviceOf(maya);
    final old = Who();
    expect(await ask(old.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right}), {'dir': 'err', 'about': 'acct-get', 'err': Accounts.approveWords});
    final asked = phone.single;
    expect(asked, containsPair('by', old.id));
    await ask(maya.id, answer(maya, asked['req'] as String, old.id, true, at: clock));
    expect((await ask(old.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right}))['blob'], pwBlob('PW'));
  });

  test('no device left on the account and no number: the password waits three days, then signs in; the words sign in at once', () async {
    final maya = await account('maya', listed: false);
    final fresh = Who(), other = Who();
    // A wrong password is wrong, and starts nothing.
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': wrong, 'wait': true}), containsPair('err', 'That password isn\'t right.'));
    final due = clock.add(Accounts.laterFor);
    final got = await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true, 'ask': {'n': 'Pixel 9', 'p': 'android'}});
    expect(got, {'dir': 'acct-get', 'name': 'maya', 'wait': true, 'req': hasLength(32), 'until': due.millisecondsSinceEpoch});
    // The words (a signature by the account key) need no approval and no wait.
    final seed = await ask(fresh.id, maya.signed('acct-seed', 'seed', fresh.id, const {}));
    expect([seed['blob'], seed['pw']], ['SEED-BLOB', pwBlob('PW')]);
    // Asked again a day later: the same wait, not a new one. Kept across a restart.
    clock = clock.add(const Duration(days: 1));
    accounts.save();
    accounts = Accounts(dataDir: dir, handles: handles, approval: true, now: () => clock, random: Random(5))..load();
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), containsPair('until', due.millisecondsSinceEpoch));
    // An app that cannot wait is told when, in words.
    expect(await ask(other.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right}), containsPair('err', Accounts.laterWords(clock.add(Accounts.laterFor))));
    // The three days over: the one that asked is handed the blob, once; the one that asked a day later is not yet.
    clock = due.add(const Duration(minutes: 1));
    expect(await ask(other.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), allOf(contains('until'), isNot(contains('blob'))));
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': wrong, 'wait': true}), containsPair('err', 'That password isn\'t right.'));
    expect((await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['blob'], pwBlob('PW'));
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), allOf(contains('until'), isNot(contains('blob'))));
  });

  test('the wait with no device left: a connection under the account\'s identity is told, as it connects too, and its refusal ends it', () async {
    final maya = await account('maya', listed: false);
    final here = deviceOf(maya);
    final fresh = Who();
    heard[fresh.id] = [];
    accounts.came(fresh.id, tellOf(fresh.id));
    final got = await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true, 'ask': {'n': 'Pixel 9', 'p': 'android'}});
    final said = {'dir': 'acct-ask', 'a': maya.address.toLowerCase(), 'req': got['req'], 'by': fresh.id, 'n': 'Pixel 9', 'p': 'android', 'at': clock.millisecondsSinceEpoch, 'until': got['until']};
    expect(here.single, said);
    clock = clock.add(const Duration(days: 2));
    expect(deviceOf(maya).single, said);
    // Signed for another asker, it ends nothing.
    expect(await ask(maya.id, answer(maya, got['req'] as String, Who().id, false, at: clock)), containsPair('dir', 'err'));
    expect(await ask(maya.id, answer(maya, got['req'] as String, fresh.id, false, at: clock)), containsPair('ok', false));
    expect(heard[fresh.id], contains(equals({'dir': 'acct-go', 'req': got['req'], 'ok': false})));
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), containsPair('err', Accounts.refusedWords));
    // After its three days would have been over: nothing was left to let in, and asking starts a new wait.
    clock = clock.add(const Duration(days: 2));
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), allOf(containsPair('until', clock.add(Accounts.laterFor).millisecondsSinceEpoch), isNot(contains('blob'))));
    expect(deviceOf(maya), hasLength(1));
  });

  test('the wait with no device left: approved by a connection of the account it is let in at once; never taken up, it lapses', () async {
    final maya = await account('maya', listed: false);
    final fresh = Who(), slow = Who();
    final got = await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true});
    final other = await ask(slow.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true});
    expect(await ask(maya.id, answer(maya, got['req'] as String, fresh.id, true, at: clock)), containsPair('ok', true));
    expect((await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['blob'], pwBlob('PW'));
    // Open for a week after its three days; after that the wait starts again.
    clock = clock.add(Accounts.laterFor + Accounts.laterOpen + const Duration(hours: 1));
    final again = await ask(slow.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true});
    expect(again, allOf(isNot(contains('blob')), containsPair('until', clock.add(Accounts.laterFor).millisecondsSinceEpoch)));
    expect(again['req'], isNot(other['req']));
  });

  test('a verified number and no device left: the code, as ever, and never the wait', () async {
    final maya = await account('maya', number: '+1 415 555 0100', listed: false);
    final fresh = Who();
    for (final auth in [right, wrong]) {
      expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': auth, 'wait': true}), {'dir': 'acct-get', 'name': 'maya', 'phone': true});
    }
    clock = clock.add(const Duration(days: 4));
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), {'dir': 'acct-get', 'name': 'maya', 'phone': true});
    expect(maya.id, isNotEmpty);
  });

  test('a verified number: an app from before, and a code, are answered exactly as before, and no device is asked', () async {
    final maya = await account('maya', number: '+1 415 555 0100');
    final phone = deviceOf(maya);
    final fresh = Who();
    expect(await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right}), {'dir': 'acct-get', 'name': 'maya', 'phone': true});
    expect(await ask(fresh.id, {'dir': 'acct-text', 'name': 'maya', 'number': '+14155550100'}), containsPair('sent', true));
    final got = await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'number': '+14155550100', 'code': texts.sent['+14155550100'], 'auth': right});
    expect(got, {'dir': 'acct-get', 'name': 'maya', 'a': maya.address.toLowerCase(), 'blob': pwBlob('PW')});
    expect(phone, isEmpty);
  });

  test('a verified number, asked to wait for a device instead of a code: a wrong password is answered as a right one, and only a right one tells a device', () async {
    final maya = await account('maya', number: '+1 415 555 0100');
    final phone = deviceOf(maya);
    final guesser = Who(), fresh = Who();
    final guess = await ask(guesser.id, {'dir': 'acct-get', 'name': 'maya', 'auth': wrong, 'wait': true});
    expect(phone, isEmpty);
    final real = await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true});
    expect(phone.single, containsPair('by', fresh.id));
    // Nothing in the two answers tells them apart: the same keys, a request's name of the same shape.
    expect(guess.keys.toList(), real.keys.toList());
    expect(guess, {'dir': 'acct-get', 'name': 'maya', 'wait': true, 'req': hasLength(32)});
    expect(real, {'dir': 'acct-get', 'name': 'maya', 'wait': true, 'req': hasLength(32)});
    // Approved, the right password is handed the blob with no code.
    await ask(maya.id, answer(maya, real['req'] as String, fresh.id, true, at: clock));
    expect((await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}))['blob'], pwBlob('PW'));
    // The guesser's made-up request names nothing.
    expect(await ask(maya.id, answer(maya, guess['req'] as String, guesser.id, true, at: clock)), containsPair('err', 'That sign-in is no longer waiting.'));
  });

  // Found when the relay audit's counting of guesses met this (2026-12-12): a right one taken back off the count, a
  // request's name kept for a right one and new for each wrong one, and the one too many waiting, each told them apart.
  test('a verified number, waiting for a device: whatever one asker or several try, and however often, right passwords are answered as wrong ones', () async {
    await account('maya', number: '+1 415 555 0100');
    // Every answer to a run of tries, each under the asker named, all from one place; names of requests by their order.
    Future<List<Object?>> run(String auth, List<(int, Duration)> tries, {required String place}) async {
      final askers = <int, Who>{};
      final names = <Object?>[];
      final said = <Object?>[];
      for (final (who, later) in tries) {
        clock = clock.add(later);
        final m = <String, Object?>{};
        await accounts.said(askers.putIfAbsent(who, Who.new).id, {'dir': 'acct-get', 'name': 'maya', 'auth': auth, 'wait': true}, m.addAll, place: place);
        if (m['req'] != null && !names.contains(m['req'])) names.add(m['req']);
        said.add([m['err'], m['wait'], if (m['req'] != null) names.indexOf(m['req']), m.keys.toList()]);
      }
      return said;
    }

    const soon = Duration(seconds: 1), next = Duration(minutes: 3);
    final runs = {
      'one asker, at once': [for (var i = 0; i < 6; i++) (0, soon)],
      'one asker, past the ten minutes': [for (var i = 0; i < 6; i++) (0, next)],
      'more askers than may wait at once': [for (var i = 0; i < 5; i++) (i, next)],
    };
    for (final MapEntry(key: what, value: tries) in runs.entries) {
      final guessed = await run(wrong, tries, place: '$what, wrong');
      clock = clock.add(const Duration(hours: 2));
      accounts.sweep();
      expect(await run(right, tries, place: '$what, right'), guessed, reason: what);
      clock = clock.add(const Duration(hours: 2));
      accounts.sweep();
    }
  });

  // The relay audit's review of this (2026-12-12): only a right password reaches a device, so a refusal said it was one.
  test('a verified number, refused by a device: the asker is told nothing, then or on its next tries, and the code still signs it in', () async {
    final maya = await account('maya', number: '+1 415 555 0100');
    final phone = deviceOf(maya);
    final fresh = Who(), guesser = Who();
    Map<String, Object?> get(String auth) => {'dir': 'acct-get', 'name': 'maya', 'auth': auth, 'wait': true};
    final real = await ask(fresh.id, get(right));
    final guess = await ask(guesser.id, get(wrong));
    expect(await ask(maya.id, answer(maya, real['req'] as String, fresh.id, false, at: clock)), containsPair('ok', false));
    expect(phone.last, containsPair('done', 'refused'));
    expect(heard[fresh.id], [real], reason: 'no word of the refusal');
    // Soon after, and once its ten minutes are over: answered as the one who never had it right.
    for (final later in const [Duration(minutes: 2), Duration(minutes: 12)]) {
      clock = clock.add(later);
      final again = await ask(fresh.id, get(right)), other = await ask(guesser.id, get(wrong));
      expect(again.keys.toList(), other.keys.toList());
      expect([again['wait'], again['req'] == real['req']], [other['wait'], other['req'] == guess['req']]);
    }
    expect(phone.where((m) => m['done'] == null), hasLength(1), reason: 'refused, it is not shown again for an hour');
    // The phone's code is the way in, as ever.
    expect(await ask(fresh.id, {'dir': 'acct-text', 'name': 'maya', 'number': '+14155550100'}), containsPair('sent', true));
    expect((await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'number': '+14155550100', 'code': texts.sent['+14155550100'], 'auth': right}))['blob'], pwBlob('PW'));
  });

  test('a device that connects while a sign-in waits is told of it; after ten minutes it is gone and the devices hear so', () async {
    final maya = await account('maya');
    final fresh = Who();
    final got = await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true});
    // Nobody connected: said, so the app can say to open Uplink on another device.
    expect(got['online'], 0);
    final req = got['req'] as String;
    final late = deviceOf(maya);
    expect(late.single, allOf(containsPair('req', req), containsPair('by', fresh.id)));
    // Someone else's connection is told nothing.
    final sam = await account('sam');
    expect(deviceOf(sam), isEmpty);
    clock = clock.add(const Duration(minutes: 11));
    accounts.sweep();
    expect(late.last, {'dir': 'acct-ask', 'a': maya.address.toLowerCase(), 'req': req, 'done': 'gone'});
    expect(await ask(maya.id, answer(maya, req, fresh.id, true, at: clock)), containsPair('err', 'That sign-in is no longer waiting.'));
    expect(deviceOf(maya), isEmpty);
    // A connection that went is not told.
    final gone = <Map<String, Object?>>[];
    accounts.came(maya.id, gone.add);
    accounts.went(maya.id, gone.add);
    await ask(fresh.id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true});
    expect(gone, isEmpty);
  });

  test('at most three sign-ins wait on an account at once', () async {
    final maya = await account('maya');
    final phone = deviceOf(maya);
    for (var i = 0; i < Accounts.asksAtOnce; i++) {
      expect(await ask(Who().id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), containsPair('wait', true));
    }
    expect(await ask(Who().id, {'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}), containsPair('err', contains('Too many sign-ins are waiting')));
    expect(phone, hasLength(Accounts.asksAtOnce));
  });

  test('over the hub: a connected device of the account is asked, answers, and the asker is told and handed the blob', () async {
    final h = Handles(texts: texts);
    final a = Accounts(handles: h, approval: true);
    final relay = Relay(hub: Hub(handles: h, accounts: a));
    addTearDown(relay.stop);
    final url = 'ws://127.0.0.1:${await relay.start(port: 0)}/hub';
    final maya = Who();
    final phone = await _Install.connect(url, as: maya, device: '11' * 16);
    expect((await phone.ask({'dir': 'claim', 'name': 'maya'}, 'claim'))['ok'], true);
    expect(await phone.ask(maya.put(maya.id), 'acct-put'), containsPair('ok', true));
    await phone.ask(maya.signed('acct-devices', 'devices', maya.id, {'add': {'d': 'ab' * 16, 'n': 'Phone', 'p': 'ios'}}), 'acct-devices');
    final fresh = Who();
    final laptop = await _Install.connect(url, as: fresh);
    final waits = await laptop.ask({'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true, 'ask': {'n': 'MacBook', 'p': 'macos'}}, 'acct-get');
    expect(waits, allOf(containsPair('wait', true), containsPair('online', 1)));
    final asked = await phone.until('acct-ask');
    expect(asked, allOf(containsPair('by', fresh.id), containsPair('n', 'MacBook'), containsPair('req', waits['req'])));
    phone.ws.add(jsonEncode(answer(maya, asked['req'] as String, fresh.id, true)));
    expect(await laptop.until('acct-go'), {'dir': 'acct-go', 'req': waits['req'], 'ok': true});
    expect((await laptop.ask({'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}, 'acct-get'))['blob'], pwBlob('PW'));
    // A second device of the account, connecting while another sign-in waits, hears of it as it connects.
    final other = await _Install.connect(url, as: Who());
    final again = await other.ask({'dir': 'acct-get', 'name': 'maya', 'auth': right, 'wait': true}, 'acct-get');
    final tablet = await _Install.connect(url, as: maya, device: '22' * 16);
    expect(await tablet.until('acct-ask'), containsPair('req', again['req']));
    for (final i in [phone, laptop, other, tablet]) {
      await i.ws.close();
    }
  });
}

class _Install {
  _Install._(this.ws, this._said);
  final WebSocket ws;
  final StreamIterator<Map> _said;

  static Future<_Install> connect(String url, {required Who as, String? device}) async {
    final ws = await WebSocket.connect(url);
    final said = StreamIterator(ws.where((d) => d is String).map((d) => jsonDecode(d as String) as Map));
    await said.moveNext();
    final nonce = _unhex(said.current['hello'] as String);
    final sig = P256.sign(as.identity, [...utf8.encode(Hub.greeting), ...nonce], _bytes(32));
    ws.add(jsonEncode({'id': Hub.nameOf(as.key), 'key': base64Encode(as.key), 'sig': base64Encode(sig), 'device': ?device}));
    await said.moveNext();
    expect(said.current['ok'], isTrue, reason: '${said.current}');
    return _Install._(ws, said);
  }

  /// The next thing heard whose `dir` is [dir] (or an `err` about it).
  Future<Map> until(String dir) async {
    for (;;) {
      expect(await _said.moveNext().timeout(const Duration(seconds: 5)), isTrue);
      final m = _said.current;
      if (m['dir'] == dir || (m['dir'] == 'err' && m['about'] == dir)) return m;
    }
  }

  Future<Map> ask(Map<String, Object?> what, String dir) {
    ws.add(jsonEncode(what));
    return until(dir);
  }
}
