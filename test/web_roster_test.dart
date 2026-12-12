// The roster pages go by in a circle's space open to websites (lib/voice/web_roster.dart), against uplink-sdk's own
// vectors (its vectors/core.json, rosters_v2), and what is refused of one.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/roles.dart';
import 'package:ghost_messaging/voice/web_roster.dart';

void main() {
  test('the SDK\'s own rosters of form 2 are read, in their space alone and unchanged', () {
    final v = jsonDecode(File('test/vectors/web_roster_vectors.json').readAsStringSync()) as Map;
    for (final r in v['rosters'] as List) {
      final j = (r['json'] as Map).cast<String, Object?>();
      expect(WebRoster.read(j, owner: '${v['owner']}', room: '${v['room']}')?.version, r['version']);
      expect(WebRoster.read(j, owner: '${v['owner']}', room: 'b' * 32), isNull);
      expect(WebRoster.read({...j, 'b': <String>[]}, owner: '${v['owner']}', room: '${v['room']}'), isNull);
    }
  });

  test('the owner\'s starts an epoch; an admin\'s may only ban, and a put-out admin\'s, a member\'s or an older one replaces nothing', () async {
    final owner = NetKeys.generate(), admin = NetKeys.generate(), member = NetKeys.generate(), other = NetKeys.generate();
    final o = NetCrypto.hex(owner.public), room = 'a' * 32;
    Future<WebRoster> say(WebRoster? held, {Set<String>? admins, Set<String> removed = const {}}) =>
        WebRoster.byOwner(KeysSigner(owner), owner: o, room: room, held: held, admins: admins ?? {admin.id}, moderators: {member.id}, removed: removed, roles: Role.defaults);
    WebRoster? read(WebRoster? r) => r == null ? null : WebRoster.read(jsonDecode(jsonEncode(r.json)), owner: o, room: room);
    final first = await say(null);
    expect(read(first), isNotNull);
    expect(first.replaces(null, owner: o), isTrue);

    final ban = await first.withBans(KeysSigner(admin), {other.id});
    expect(read(ban)!.banned, {other.id});
    expect(ban!.replaces(first, owner: o), isTrue);
    expect(first.replaces(ban, owner: o), isFalse, reason: 'an older one said again');
    expect(await first.withBans(KeysSigner(member), {other.id}), isNull, reason: 'a moderator signs none');

    final without = await say(ban, admins: {}, removed: {admin.id});
    expect(without.epoch, 2);
    expect(without.replaces(ban, owner: o), isTrue);
    final late = await ban.withBans(KeysSigner(admin), {});
    expect(read(late), isNotNull);
    expect(late!.replaces(without, owner: o), isFalse, reason: 'put out since');
  });
}
