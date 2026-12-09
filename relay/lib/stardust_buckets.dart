import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Which of a person's Stardust may leave their account (Matt, 2026-12-08: "it should be tightly integrated into our
/// system to buy cosmetics, buy VPN bandwidth, we should be able to earn them by running relays or inviting users. We
/// want to avoid this being able to be gamified"). The design is the app's docs/stardust_token.md.
///
/// handles.dart keeps each person's total, as it always has. This keeps how much of that total is:
///
/// - **bound**: Stardust that was given, not earned: the welcome gift, bounties, the admin page's gifts, invite rewards.
///   It spends on anything in the app, and can be sent to a friend (where it arrives bound), but never withdrawn to the
///   chain. A thousand fresh installs farming the welcome gift make nothing that can leave the app.
/// - **held**: earned (a relay's day, say) and not final yet. Each amount is held until its date, with what it was for
///   ([_Held.ref]), and can be taken back until then ([clawback]) if the earning turns out to be fake. It spends in the
///   app, last of all, but can't be sent or withdrawn.
/// - **debt**: what was taken back after it had been spent. It blocks sending and withdrawing until earnings pay it.
/// - **free**: the rest, `total − bound − held − debt` and never less than nothing: what may be withdrawn.
///
/// Spending in the app ([spent]) takes bound first, then free, then held: the most restricted goes first, and what may
/// still be taken back is touched last. Sending ([sent]) moves bound first, and the receiver gets it bound.
///
/// Turned on over a relay that already has balances, everything everyone has is bound ([seed]): it keeps every use it
/// had in the app, and amounts that were earned (past relay rewards) can be freed by hand ([release]).
///
/// Kept in `stardust.json` beside handles.json, written whole (to a file beside, renamed over) on every change.
class StardustBuckets {
  StardustBuckets({this.dataDir, DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// Where `stardust.json` is kept; null keeps nothing across restarts.
  final Directory? dataDir;
  final DateTime Function() _now;

  final Map<String, int> _bound = {};
  final Map<String, List<_Held>> _held = {};
  final Map<String, int> _debt = {};

  /// Whether the balances there were when this was turned on have been bound ([seed]).
  bool seeded = false;

  File? get _file => dataDir == null ? null : File('${dataDir!.path}/stardust.json');

  /// Reads `stardust.json`, where there is one. All of it or none: a file that can't be read whole is taken as none,
  /// [seeded] stays false and [seed] binds every balance again, so what can't be read is bound, never free (2026-12-08
  /// audit: a file read partway kept `seeded` and lost the bound after it).
  void load() {
    final file = _file;
    if (file == null || !file.existsSync()) return;
    try {
      final j = jsonDecode(file.readAsStringSync()) as Map;
      final bound = <String, int>{}, debt = <String, int>{};
      final held = <String, List<_Held>>{};
      (j['bound'] as Map? ?? const {}).forEach((id, n) => bound[id as String] = (n as num).toInt());
      (j['debt'] as Map? ?? const {}).forEach((id, n) => debt[id as String] = (n as num).toInt());
      (j['held'] as Map? ?? const {}).forEach((id, list) => held[id as String] = [for (final h in list as List) _Held.fromJson(h as Map)]);
      _bound.addAll(bound);
      _debt.addAll(debt);
      _held.addAll(held);
      seeded = j['seeded'] == true;
    } catch (e) {
      stderr.writeln('stardust: stardust.json could not be read ($e): every balance is bound again');
      try {
        file.copySync('${file.path}.unread-${_now().millisecondsSinceEpoch}');
      } catch (_) {}
    }
  }

  void _save() {
    final file = _file;
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      final tmp = File('${file.path}.tmp')
        ..writeAsStringSync(jsonEncode({
          'v': 1,
          'seeded': seeded,
          'bound': _bound,
          'debt': _debt,
          'held': {for (final e in _held.entries) e.key: [for (final h in e.value) h.toJson()]},
        }));
      tmp.renameSync(file.path);
    } catch (_) {}
  }

  /// The first time this is turned on: every balance there is ([totals], by id) is bound. Done once; later calls do
  /// nothing.
  void seed(Map<String, int> totals) {
    if (seeded) return;
    totals.forEach((id, n) {
      if (n > 0) _bound[id] = (_bound[id] ?? 0) + n;
    });
    seeded = true;
    _save();
  }

  int boundOf(String id) => _bound[id] ?? 0;
  int debtOf(String id) => _debt[id] ?? 0;

  /// What [id] has held and not final yet; what has come to its date is free from now on.
  int heldOf(String id) {
    _vest(id);
    return (_held[id] ?? const <_Held>[]).fold(0, (a, h) => a + h.n);
  }

  /// What of [total] may be withdrawn: neither bound, nor held, nor owed.
  int freeOf(String id, int total) => max(0, total - boundOf(id) - heldOf(id) - debtOf(id));

  /// What of [total] may be sent to a friend: bound and free, not held, and nothing while a debt is owed beyond it.
  int sendableOf(String id, int total) => max(0, total - heldOf(id) - debtOf(id));

  /// The held amounts of [id] as the app shows them: how many, until when (ms), and what for.
  List<Map<String, Object?>> heldList(String id) {
    _vest(id);
    return [for (final h in _held[id] ?? const <_Held>[]) {'n': h.n, 'until': h.until, 'why': h.ref}];
  }

  /// [n] came to [id] bound (a gift: the welcome, a bounty, an invite reward).
  void bind(String id, int n) {
    if (n <= 0) return;
    _bound[id] = boundOf(id) + n;
    _save();
  }

  /// [n] came to [id] earned, held for [hold] under [ref] (what it was for, as [clawback] will name it). [of] is what
  /// was earned, where some of it paid a debt and only [n] came to the total: taken back, all of [of] is owed.
  void hold(String id, int n, {int? of, required Duration hold, required String ref}) {
    final whole = max(n, of ?? n);
    if (whole <= 0) return;
    (_held[id] ??= []).add(_Held(n: max(0, n), of: whole, until: _now().add(hold).millisecondsSinceEpoch, ref: ref));
    _save();
  }

  /// [id] owes [n] more: a gift taken back after it was spent or sent on (handles.dart's takeBack).
  void owe(String id, int n) {
    if (n <= 0) return;
    _debt[id] = debtOf(id) + n;
    _save();
  }

  /// Of [n] coming in to [id] (earned, or from the chain), what is left once its debt is paid; the debt is paid by it.
  int payDebt(String id, int n) {
    final owed = debtOf(id);
    if (owed <= 0 || n <= 0) return n;
    final pay = min(owed, n);
    if (owed == pay) {
      _debt.remove(id);
    } else {
      _debt[id] = owed - pay;
    }
    _save();
    return n - pay;
  }

  /// [n] was taken from [id] for something in the app (the shop, the VPN); [total] is what it has after. Bound goes
  /// first, then free, then held.
  void spent(String id, int n, int total) {
    final b = min(boundOf(id), max(0, n));
    _setBound(id, boundOf(id) - b);
    _fit(id, total);
    _save();
  }

  /// [n] was sent from [from] (which has [total] after) to [to]: the part of it that was bound arrives bound. How much
  /// that was.
  int sent(String from, String to, int n, int total) {
    final b = min(boundOf(from), max(0, n));
    _setBound(from, boundOf(from) - b);
    if (b > 0) _bound[to] = boundOf(to) + b;
    _fit(from, total);
    _save();
    return b;
  }

  /// [id]'s total changed some other way (taken by the admin page, withdrawn): its buckets are made to fit [total].
  void fit(String id, int total) {
    if (_fit(id, total)) _save();
  }

  /// Bound and held never come to more than the total: where they would, held amounts give way first (those final
  /// last, first), then bound. Whether anything changed.
  bool _fit(String id, int total) {
    _vest(id);
    var over = boundOf(id) + heldOf(id) - (total < 0 ? 0 : total);
    if (over <= 0) return false;
    final held = _held[id];
    if (held != null) {
      held.sort((a, b) => a.until.compareTo(b.until));
      for (var i = held.length - 1; i >= 0 && over > 0; i--) {
        final take = min(held[i].n, over);
        held[i].n -= take;
        over -= take;
      }
      // An amount spent to nothing stays (with nothing left) until its date, so a take-back still finds it ([clawback]).
    }
    if (over > 0) _setBound(id, boundOf(id) - over);
    return true;
  }

  void _setBound(String id, int n) => n > 0 ? _bound[id] = n : _bound.remove(id);

  /// Held amounts whose date has come are free: they are dropped from the list.
  void _vest(String id) {
    final held = _held[id];
    if (held == null) return;
    final now = _now().millisecondsSinceEpoch;
    final before = held.length;
    held.removeWhere((h) => h.until <= now);
    if (held.isEmpty) _held.remove(id);
    if (held.length != before) _save();
  }

  /// Takes back what [id] was given under [ref] (refs that start with it, so `relay:abc` takes every day of that
  /// relay), where it is still held. [total] is what [id] has now. Answers how much the caller must take from the total
  /// now: from what is held and free, never from what is bound (2026-12-08 audit: bound gifts, farmed and sent in,
  /// could stand in for spent earnings and leave no debt). Whatever of it had been spent and can't be taken is owed.
  int clawback(String id, String ref, int total) {
    _vest(id);
    final held = _held[id];
    if (held == null) return 0;
    var owed = 0;
    held.removeWhere((h) {
      if (!h.ref.startsWith(ref)) return false;
      owed += h.of;
      return true;
    });
    if (held.isEmpty) _held.remove(id);
    if (owed == 0) return 0;
    final take = min(owed, max(0, total - boundOf(id)));
    if (owed > take) _debt[id] = debtOf(id) + owed - take;
    _fit(id, total - take);
    _save();
    return take;
  }

  /// Frees up to [n] of [id]'s bound Stardust (the admin page, for amounts that were earned before this was on). How
  /// much it freed.
  int release(String id, int n) {
    final b = min(boundOf(id), max(0, n));
    if (b == 0) return 0;
    _setBound(id, boundOf(id) - b);
    _save();
    return b;
  }

  /// [id]'s Stardust left for its wallet (stardust_v2.dart): bound, held and owed are all dropped, since what moved
  /// was planned from them (held minted at its date, the debt kept back).
  void clear(String id) {
    final b = _bound.remove(id), h = _held.remove(id), d = _debt.remove(id);
    if (b != null || h != null || d != null) _save();
  }

  /// [from] moved to new keys as [to] (moves.dart): its buckets are [to]'s.
  void move(String from, String to) {
    if (from == to) return;
    final b = _bound.remove(from);
    if (b != null) _bound[to] = boundOf(to) + b;
    final d = _debt.remove(from);
    if (d != null) _debt[to] = debtOf(to) + d;
    final h = _held.remove(from);
    if (h != null) (_held[to] ??= []).addAll(h);
    if (b != null || d != null || h != null) _save();
  }

  /// The three of [id] for the app's message (handles.dart's `souls`): bound, held and free.
  Map<String, Object?> said(String id, int total) => {'bound': boundOf(id), 'held': heldOf(id), 'free': freeOf(id, total), 'debt': debtOf(id)};
}

/// An earned amount not final yet: [n] still held of the [of] given, until [until] (ms), for [ref].
class _Held {
  _Held({required this.n, required this.of, required this.until, required this.ref});
  int n;
  final int of, until;
  final String ref;

  Map<String, Object?> toJson() => {'n': n, 'of': of, 'until': until, 'ref': ref};
  factory _Held.fromJson(Map j) => _Held(n: (j['n'] as num).toInt(), of: (j['of'] as num).toInt(), until: (j['until'] as num).toInt(), ref: j['ref'] as String);
}
