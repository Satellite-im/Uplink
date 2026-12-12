import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/ui/circles/new_circle.dart' show CirclePerson, circlePeople;
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/voice.dart' show VoiceChannel;

/// The circles this account owns or helps run, by name: its owner, an admin the owner made, or a role that lets it
/// change the circle, its spaces or its roles. Not one where it may only invite, as everyone may by default.
List<Circle> managedCircles() {
  final circles = Circles.instance;
  bool runs(Circle c) => circles.canEdit(c) || circles.can(c, CirclePerm.circle) || circles.can(c, CirclePerm.spaces) || circles.can(c, CirclePerm.roles);
  return [for (final c in circles.all) if (runs(c)) c]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// The spaces of the account's own, in no circle, that it made (and so owns), by name.
List<VoiceChannel> ownSpaces() => [for (final s in Voice.instance.own) if (s.circle == null && s.mine) s]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

/// This device's id among the circles' people: the account's.
String? myId() => Circles.instance.signer?.id;

/// Someone known in one or more of the circles looked after here: where they are, as what, and where they are banned.
class AdminPerson {
  AdminPerson(this.id, this.name);
  final String id;
  String name;

  /// Each circle they are known in, with how it knows them.
  final List<({Circle circle, CirclePerson person})> memberships = [];

  /// The circles they are banned from.
  final List<Circle> bannedFrom = [];

  bool get here => memberships.any((m) => m.person.here);

  /// Whether this device may put them out of [c]: as [CircleManifest.mayRemove] says, for whoever is signing here.
  bool mayRemoveFrom(Circle c) {
    final me = myId();
    return me != null && me != id && c.manifest.mayRemove(me, id);
  }

  /// The circles they could be banned from here: those they are in and this device may remove them from.
  List<Circle> get bannable => [for (final m in memberships) if (!bannedFrom.contains(m.circle) && mayRemoveFrom(m.circle)) m.circle];
}

/// Everyone known in [circles], each once, with their memberships and bans: the people page's list, those here first,
/// then by name. The account itself is left out.
List<AdminPerson> peopleOf(List<Circle> circles) {
  final me = myId();
  final byId = <String, AdminPerson>{};
  for (final c in circles) {
    for (final p in circlePeople(c)) {
      if (p.me || p.id == me) continue;
      final a = byId.putIfAbsent(p.id, () => AdminPerson(p.id, p.name));
      if (a.name.isEmpty && p.name.isNotEmpty) a.name = p.name;
      a.memberships.add((circle: c, person: p));
    }
    final seen = Circles.instance.seenIn(c);
    for (final id in c.manifest.removed) {
      if (id == me) continue;
      final a = byId.putIfAbsent(id, () => AdminPerson(id, seen[id] ?? ''));
      a.bannedFrom.add(c);
    }
  }
  final people = byId.values.toList();
  for (final p in people) {
    if (p.name.isEmpty) p.name = '${p.id.substring(0, 8)}…';
  }
  people.sort((a, b) => a.here != b.here ? (a.here ? -1 : 1) : a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return people;
}

/// Whether [p] answers [query]: by their name or the start of their id, case aside.
bool personMatches(AdminPerson p, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return p.name.toLowerCase().contains(q) || p.id.startsWith(q.replaceAll('@', ''));
}
