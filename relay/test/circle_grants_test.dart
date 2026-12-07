import 'dart:convert';
import 'dart:math';

import 'package:ghost_relay/circle_grants.dart';
import 'package:ghost_relay/files_roster.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:test/test.dart';

/// A circle's grant to a circle relay, checked as a relay checks it (lib/circle_grants.dart). The app's
/// test/circle_relays_test.dart checks grants the app itself makes against the same code.
final _random = Random(7);
List<int> _bytes() => List.generate(32, (_) => _random.nextInt(256));

class _Key {
  _Key() : scalar = _bytes() {
    public = P256.publicOf(scalar);
  }
  final List<int> scalar;
  late final List<int> public;
  String get hex => hexOf(public);
  String get id => FilesRoster.idOf(public);
  String signHex(List<int> m) => hexOf(P256.sign(scalar, m, _bytes()));

  Map<String, Object?> sign(Map<String, Object?> body) {
    final m = {...body, 'by': id, 'key': hex};
    return {...m, 'sig': base64.encode(P256.sign(scalar, CircleGrant.canonical(m), _bytes()))};
  }
}

void main() {
  final owner = _Key(), admin = _Key(), member = _Key();
  final relay = 'ab' * 16, room = 'cd' * 32;
  final now = DateTime.utc(2026, 12, 6);
  final until = now.add(const Duration(days: 90)).millisecondsSinceEpoch;

  /// The owner's admin list at generation [gv], naming [admins].
  String list(int gv, List<_Key> admins) {
    final g = {for (final a in admins) a.id: owner.signHex(utf8.encode('ghost-circle admin|${owner.hex}|${a.id}'))};
    final sorted = Map.fromEntries(g.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
    final gs = owner.signHex(utf8.encode('ghost-circle grants|${owner.hex}|$gv|${jsonEncode(sorted)}'));
    return base64.encode(utf8.encode(jsonEncode({'g': sorted, 'gs': gs, 'gv': gv, 'o': owner.hex})));
  }

  Map<String, Object?> body({String roster = '', int? until0}) =>
      {'t': 'relay-grant', 'v': 1, 'relay': relay, 'addr': 'ghost-relay://$relay?via=wss%3A%2F%2Fbox.test%2Fhub', 'room': room, 'owner': owner.id, 'disk': 1000, 'up': 5, 'down': 0, 'until': until0 ?? until, 'roster': roster};

  test('the owner\'s grant is believed; changed, run out or reaching too far, it is not', () {
    final g = owner.sign(body());
    final c = CircleGrant.check(g, now: now)!;
    expect([c.relay, c.room, c.owner, c.by, c.disk, c.up], [relay, room, owner.id, owner.id, 1000, 5]);
    expect(CircleGrant.check(jsonEncode(g), now: now), isNotNull, reason: 'as JSON text too');
    expect(CircleGrant.check({...g, 'disk': 9999}, now: now), isNull);
    expect(CircleGrant.check(g, now: now.add(const Duration(days: 91))), isNull);
    expect(CircleGrant.check(owner.sign(body(until0: now.add(const Duration(days: 200)).millisecondsSinceEpoch)), now: now), isNull);
    expect(CircleGrant.check({...g, 'by': member.id}, now: now), isNull, reason: 'by must be the key\'s');
  });

  test('an address naming a Direct node, or no official relay, is refused; a direct node id rides along where given', () {
    final node = 'ef' * 32;
    expect(CircleGrant.check(owner.sign({...body(), 'addr': 'ghost-relay://$relay?n=$node&via=wss%3A%2F%2Fbox.test%2Fhub'}), now: now), isNull);
    expect(CircleGrant.check(owner.sign({...body(), 'addr': 'ghost-relay://$relay'}), now: now), isNull);
    expect(CircleGrant.check(owner.sign({...body(), 'addr': 'ghost-relay://${'01' * 16}?via=box.test'}), now: now), isNull, reason: 'another relay\'s');
    expect(CircleGrant.check(owner.sign({...body(), 'direct': 'nope'}), now: now), isNull);
    expect(CircleGrant.check(owner.sign({...body(), 'direct': node}), now: now)?.direct, node);
    expect(CircleGrant.check(owner.sign(body()), now: now)?.direct, isNull);
  });

  test('an admin\'s grant is believed through the owner\'s list; a member\'s, or one with a list the owner didn\'t sign, is not', () {
    expect(CircleGrant.check(admin.sign(body(roster: list(3, [admin]))), now: now)?.admins, {admin.id});
    expect(CircleGrant.check(member.sign(body(roster: list(3, [admin]))), now: now), isNull);
    expect(CircleGrant.check(admin.sign(body()), now: now), isNull, reason: 'no list');
    // A list made by the admin themselves, under their own key as "owner".
    final forged = base64.encode(utf8.encode(jsonEncode({'g': {admin.id: admin.signHex(utf8.encode('x'))}, 'gs': '', 'gv': 0, 'o': admin.hex})));
    expect(CircleGrant.check(admin.sign(body(roster: forged)), now: now), isNull);
  });

  test('the book keeps the newest admin list for each room, refuses older ones, and ends a grant on the owner\'s withdraw', () {
    final book = CircleGrantBook(now: () => now);
    expect(book.take(admin.sign(body(roster: list(4, [admin, member])))), isNotNull);
    // The owner removed the member as admin (generation 5); the member's grant under the old list is refused.
    expect(book.take(admin.sign(body(roster: list(5, [admin]), until0: until + 1))), isNotNull);
    expect(book.take(member.sign(body(roster: list(4, [admin, member]), until0: until + 2))), isNull);
    expect(book.live(relay: relay).single.by, admin.id);

    final w = {'t': 'relay-withdraw', 'v': 1, 'relay': relay, 'room': room, 'at': now.millisecondsSinceEpoch};
    expect(book.withdraw(member.sign(w)), isFalse);
    expect(book.withdraw(owner.sign(w)), isTrue);
    expect(book.live(), isEmpty);
  });

  test('the official relay\'s checks: a signed grant believed for the relay showing it, again as it dials again; a withdraw ends it', () {
    final checks = CircleGrantChecks();
    final g = owner.sign(body());
    expect(checks.grant(g, relay: relay, now: now), room);
    expect(checks.grant(g, relay: relay, now: now), room, reason: 'the same grant shown again on a new link');
    expect(checks.grant(g, relay: 'ef' * 16, now: now), isNull, reason: 'another relay showing it');
    expect(checks.grant({...g, 'disk': 1 << 40}, relay: relay, now: now), isNull, reason: 'changed after signing');
    expect(checks.grant(member.sign(body()), relay: relay, now: now), isNull, reason: 'a member grants nothing');
    final w = {'t': 'relay-withdraw', 'v': 1, 'relay': relay, 'room': room, 'at': now.millisecondsSinceEpoch};
    expect(checks.withdraw(member.sign(w), relay: relay), isNull);
    expect(checks.withdraw(owner.sign(w), relay: relay), room);
    expect(checks.withdraw(owner.sign(w), relay: relay), isNull, reason: 'nothing left to end');
  });
}
