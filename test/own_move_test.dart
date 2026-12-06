import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/hub_link.dart';
import 'package:ghost_messaging/net/move_statement.dart';
import 'package:ghost_messaging/net/moves.dart';
import 'package:ghost_messaging/net/packet.dart';
import 'package:ghost_messaging/net/switchboard.dart';

import 'account_flow_test.dart' show Device, FakeTexts;

/// What the relay says of moves, and this device's own identity moved from another device (docs/COMPROMISE_RECOVERY.md,
/// sections 4 and 7; stage 1, the read side: the relay says these once stage 2 is deployed).
void main() {
  late KeysSigner me, next, friend, friendNext;
  setUp(() {
    me = KeysSigner(NetKeys.generate());
    next = KeysSigner(NetKeys.generate());
    friend = KeysSigner(NetKeys.generate());
    friendNext = KeysSigner(NetKeys.generate());
    Moves.instance = Moves();
  });
  tearDown(() => Moves.instance = Moves());

  test('a relay that refuses this identity as moved: the move is taken, and the hub isn\'t dialled again', () async {
    final move = (await MoveStatement.make(me, next)).toJson();
    var dialled = 0;
    final hub = HubCarrier(
      url: 'wss://relay.test/hub',
      signer: me,
      retry: const Duration(milliseconds: 10),
      dial: (_) async {
        dialled++;
        return _Link([
          {'hello': 'ab' * 32},
          {'ok': false, 'err': 'moved', 'move': move},
        ]);
      },
    );
    await hub.start();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(Moves.instance.retired(me.id), isTrue);
    expect(Moves.instance.current(me.id), next.id);
    expect(hub.state.value, CarrierState.down);
    expect(hub.problem, contains('started over with new keys'));
    expect(dialled, 1, reason: 'every try would be refused the same');
    await hub.stop();
  });

  test('a refusal that says moved with someone else\'s move is an ordinary refusal: nothing is taken', () async {
    final theirs = (await MoveStatement.make(friend, friendNext)).toJson();
    final hub = HubCarrier(
      url: 'wss://relay.test/hub',
      signer: me,
      retry: const Duration(seconds: 30),
      dial: (_) async => _Link([
        {'hello': 'ab' * 32},
        {'ok': false, 'err': 'moved', 'move': theirs},
      ]),
    );
    await hub.start();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(Moves.instance.retired(friend.id), isFalse);
    expect(hub.problem, contains('refused'));
    await hub.stop();
  });

  test('a friend\'s move said by the relay as this device writes to them is taken, and why it didn\'t go is said', () async {
    final move = (await MoveStatement.make(friend, friendNext)).toJson();
    final hub = HubCarrier(
      url: 'wss://relay.test/hub',
      signer: me,
      dial: (_) async => _Link([
        {'hello': 'ab' * 32},
        {'ok': true},
        {'moved': friend.id, 'move': move},
      ]),
    );
    await hub.start();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(Moves.instance.current(friend.id), friendNext.id);
    expect(hub.refusedWhy[friend.id], 'they started over with new keys');
    await hub.stop();
  });

  test('a device of an account that moved to new keys keeps everything: the relay says moved, and the move is taken', () async {
    final handles = Handles(texts: FakeTexts())..load();
    final accounts = Accounts(handles: handles);
    final phone = _MovedDevice(accounts, handles);
    await phone.claim('maya');
    final draft = phone.account.draft();
    await phone.account.create(draft, 'correct horse battery');
    expect(phone.account.signedIn, isTrue);
    // The account moved from another device: its list is gone, so this one isn't on it (stage 2's acct-hello).
    phone.moved = {'a': draft.address, 'to': 'ab' * 20, 'day': '2026-12-06', 'move': (await MoveStatement.make(KeysSigner(phone.keys), next)).toJson()};
    await phone.account.check();
    expect(phone.account.signedIn, isTrue, reason: 'very likely the person\'s own device, with history worth keeping');
    expect(phone.secrets, isNotEmpty);
    expect(phone.account.removedHere, isFalse);
    expect(Moves.instance.current(phone.keys.id), next.id);
  });

  test('once this identity has moved, nothing is sent from it; nor to an id that moved', () async {
    final board = Switchboard(me: me.id, peers: _NoPeers());
    final to = Peer(id: friend.id, key: friend.publicKey);
    Moves.instance.take(await MoveStatement.make(friend, friendNext));
    expect((await board.send(to, Envelope(kind: 'm'))).tried, ['they started over with new keys']);
    Moves.instance.take(await MoveStatement.make(me, next));
    final other = KeysSigner(NetKeys.generate());
    expect((await board.send(Peer(id: other.id, key: other.publicKey), Envelope(kind: 'm'))).tried, ['this account started over with new keys on another device']);
  });
}

class _Link implements HubLink {
  _Link(List<Map<String, Object?>> said) {
    scheduleMicrotask(() async {
      for (final m in said) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (!_said.isClosed) _said.add(jsonEncode(m));
      }
    });
  }
  final _said = StreamController<Object>();
  @override
  Stream<Object> get said => _said.stream;
  @override
  void say(Object message) {}
  @override
  Future<void> close() async {
    if (!_said.isClosed) await _said.close();
  }
}

class _NoPeers implements PeerBook {
  @override
  Peer? byId(String id) => null;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

/// A device whose relay says its account moved, as stage 2's relay answers acct-hello for the old account.
class _MovedDevice extends Device {
  _MovedDevice(super.relayAccounts, super.handles);
  Map<String, Object?>? moved;
  @override
  Future<Map<String, dynamic>> ask(Map<String, Object?> what) async {
    if (moved != null && what['dir'] == 'acct-hello') return {'dir': 'acct-hello', 'a': what['a'], 'known': false, 'account': true, 'moved': moved};
    return super.ask(what);
  }
}
