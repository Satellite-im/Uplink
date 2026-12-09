/// Stardust shown but not usable yet (relay/lib/stardust_locks.dart; Matt, 2026-12-08: "Make new accounts have the funds
/// locked but in the account so they can't interact with them but can see what they WILL get when their accounts have
/// the right age and phone number so it's still enticing for new users").
///
/// The relay says it with the count (`{"dir":"souls", "locked": {...}}`): how much, each part with why and what it
/// waits for, and the days the account and its number were first held, for the days left.
library;

class LockedSouls {
  const LockedSouls({required this.n, required this.parts, this.since, this.phoneSince, this.age = 30});

  final int n;
  final List<LockedPart> parts;

  /// The day the account's username was first held, and the day its number was verified (null: none yet).
  final DateTime? since, phoneSince;

  /// How many days old each must be.
  final int age;

  static LockedSouls? from(Object? j) {
    if (j is! Map || j['n'] is! int || (j['n'] as int) <= 0) return null;
    return LockedSouls(
      n: j['n'] as int,
      parts: [
        for (final p in (j['list'] as List? ?? const []))
          if (p is Map && p['n'] is int) LockedPart(n: p['n'] as int, why: '${p['why'] ?? ''}', friend: p['until'] == 'friend' ? '${p['friend'] ?? ''}' : null),
      ],
      since: _day(j['since']),
      phoneSince: _day(j['phoneSince']),
      age: j['age'] is int ? j['age'] as int : 30,
    );
  }

  static DateTime? _day(Object? s) => s is String ? DateTime.tryParse('${s}T00:00:00Z') : null;

  Map<String, Object?> toJson() => {
    'n': n,
    'list': [for (final p in parts) {'n': p.n, 'why': p.why, 'until': p.friend == null ? 'grown' : 'friend', 'friend': ?p.friend}],
    if (since != null) 'since': since!.toIso8601String().substring(0, 10),
    if (phoneSince != null) 'phoneSince': phoneSince!.toIso8601String().substring(0, 10),
    'age': age,
  };

  /// What waits for this account to be grown (the welcome gift), and what waits for friends.
  int get grownN => parts.where((p) => p.friend == null).fold(0, (s, p) => s + p.n);
  int get friendsN => parts.where((p) => p.friend != null).fold(0, (s, p) => s + p.n);

  /// Days until the account is [age] days old; 0 once it is, null where the relay hasn't said.
  int? accountDaysLeft(DateTime now) => since == null ? null : _left(since!, now);

  /// Days until the number is [age] days old; null with no number verified.
  int? phoneDaysLeft(DateTime now) => phoneSince == null ? null : _left(phoneSince!, now);

  int _left(DateTime from, DateTime now) {
    final d = age - now.toUtc().difference(from).inDays;
    return d < 0 ? 0 : d;
  }
}

class LockedPart {
  const LockedPart({required this.n, required this.why, this.friend});
  final int n;
  final String why;

  /// The friend's username it waits on (empty where they have none); null for the welcome gift.
  final String? friend;
}
