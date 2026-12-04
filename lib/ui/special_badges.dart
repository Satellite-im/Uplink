/// Special badges (Matt, 2026-11-19: "allow me to see all users who signed up on the relay and issue special badges and
/// souls"): given from the admin page (lib/ui/admin_page.dart) and kept by the relay (relay/lib/handles.dart
/// `specialBadges`), drawn beside a person's name where the verified-number badge is, and named on their profile card.
/// Who has which comes with the verified-number answer (Me.badges), so drawing them asks the relay nothing more.
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_type.dart';
import '../me/me.dart';
import 'plugins_page/plugin_art.dart' show PluginHues;
import 'nav_bar.dart' show HoverTip;

/// One badge: its id on the relay, what it is called, its icon and colour.
@immutable
class SpecialBadge {
  const SpecialBadge(this.id, this.name, this.about, this.icon, this.hue);
  final String id;
  final String name;
  final String about;
  final LucideIcon icon;
  final String hue;
}

/// A bug and a heart, which the app's sets don't carry (Phosphor's, by tool/phosphor.mjs).
const _bug = LucideIcon.phosphor('bug', 'M208,128v16a80,80,0,0,1-160,0V128Z', 'M144,92a12,12,0,1,1,12,12A12,12,0,0,1,144,92ZM100,80a12,12,0,1,0,12,12A12,12,0,0,0,100,80Zm116,64A87.76,87.76,0,0,1,213,167l22.24,9.72A8,8,0,0,1,232,192a7.89,7.89,0,0,1-3.2-.67L207.38,182a88,88,0,0,1-158.76,0L27.2,191.33A7.89,7.89,0,0,1,24,192a8,8,0,0,1-3.2-15.33L43,167A87.76,87.76,0,0,1,40,144v-8H16a8,8,0,0,1,0-16H40v-8a87.76,87.76,0,0,1,3-23L20.8,79.33a8,8,0,1,1,6.4-14.66L48.62,74a88,88,0,0,1,158.76,0l21.42-9.36a8,8,0,0,1,6.4,14.66L213,89.05a87.76,87.76,0,0,1,3,23v8h24a8,8,0,0,1,0,16H216ZM56,120H200v-8a72,72,0,0,0-144,0Zm64,95.54V136H56v8A72.08,72.08,0,0,0,120,215.54ZM200,144v-8H136v79.54A72.08,72.08,0,0,0,200,144Z');
const _heart = LucideIcon.phosphor('heart', 'M232,102c0,66-104,122-104,122S24,168,24,102A54,54,0,0,1,78,48c22.59,0,41.94,12.31,50,32,8.06-19.69,27.41-32,50-32A54,54,0,0,1,232,102Z', 'M178,40c-20.65,0-38.73,8.88-50,23.89C116.73,48.88,98.65,40,78,40a62.07,62.07,0,0,0-62,62c0,70,103.79,126.66,108.21,129a8,8,0,0,0,7.58,0C136.21,228.66,240,172,240,102A62.07,62.07,0,0,0,178,40ZM128,214.8C109.74,204.16,32,155.69,32,102A46.06,46.06,0,0,1,78,56c19.45,0,35.78,10.36,42.6,27a8,8,0,0,0,14.8,0c6.82-16.67,23.15-27,42.6-27a46.06,46.06,0,0,1,46,46C224,155.61,146.24,204.15,128,214.8Z');

/// Uplink's own logo, the speech bubble with UP LINK cut out of it, for the team's badge (GMFB-81: it was the ghost of
/// the app's old name): traced on Phosphor's 256 grid from assets/art/loading-logo-still.webp by potrace (smoothed,
/// `-t 20 -a 1.3 -O 1.5`, at 96% with a margin round it), filled whole, the letters left clear.
const uplinkLogoIcon = LucideIcon.phosphor('uplink', '', 'M 106.9 34.6 c -2.3 2.4 -7.1 7.5 -9.1 9.9 c -2.1 2.4 -10.7 11.6 -13.1 14.1 c -1.5 1.5 -1.5 1.5 -16.1 1.5 c -8 0 -18.7 0.1 -23.7 0.2 c -14.1 0.3 -13.2 -0.6 -17.3 17.2 c -0.6 2.6 -1.6 7.1 -2.3 9.8 c -2.1 8.7 -3.1 13.3 -4.1 17.9 c -0.5 2.4 -1.4 6.1 -1.9 8.2 c -0.9 3.5 -2.5 10.6 -5.6 24.4 c -0.7 3.3 -1.8 8 -2.4 10.6 c -0.6 2.5 -1.4 6 -1.8 7.8 c -1.4 6.4 -3.6 15.7 -4 16.3 c -0.3 0.5 -0.4 1.5 -0.4 3.6 c 0 3.3 -0.6 2.5 6.8 9.4 c 13.4 12.4 10.5 11.1 24.6 11.2 c 9.9 0.1 11.3 0.2 11.8 0.5 c 0.3 0.2 4 3.9 8.1 8.2 c 16.9 17.5 16.6 17.3 18.2 16.9 c 1.3 -0.3 1.4 -1.3 0.9 -5.4 c -3 -22.6 -3 -21.9 -1.5 -22.5 c 0.5 -0.2 20.2 -0.3 80.2 -0.3 c 79.5 0 79.5 0 80.8 -0.8 c 2.7 -1.5 3 -2.2 4.9 -10.8 c 4.7 -21.4 6 -27.5 7 -31.4 c 0.6 -2.5 1.6 -6.9 2.2 -9.7 c 0.6 -2.8 1.2 -5.4 1.4 -5.8 c 0.2 -0.5 0.3 -1.5 0.3 -3.4 c 0 -3.6 -0.4 -4 -10.2 -12.7 c -1.2 -1.1 -4.5 -4.1 -7.3 -6.7 c -2.8 -2.6 -7 -6.5 -9.2 -8.5 c -5.8 -5.3 -6.7 -6.1 -11.8 -10.9 c -4.4 -4.2 -10.1 -9.5 -17.4 -16.2 c -5.2 -4.8 -9.3 -8.6 -12.9 -12 c -5.2 -4.9 -0.4 -4.4 -38.7 -4.5 c -30.4 0 -32.8 -0.1 -33.2 -0.5 c -0.4 -0.4 -0.4 -1 -0.4 -13.1 c 0.1 -15.3 0 -15.3 -2.9 -12.2 Z m -2.5 11.7 c 0.2 0.5 -5.2 23.1 -8.7 36.5 c -0.7 2.8 -1.8 6.8 -2.3 8.9 c -0.6 2.1 -1.9 7.2 -3 11.4 c -1.1 4.2 -2.5 9.7 -3.2 12.2 c -2.2 8.4 0.8 7.4 -24.7 7.4 c -23 0 -22.2 0 -24.8 -1.7 c -4.3 -2.8 -5.2 -5.6 -3.8 -11.7 c 1.8 -8 7.6 -31.9 8.2 -34 c 0.8 -2.9 0.5 -2.8 9.2 -2.8 c 11.5 -0.1 10.9 -3.2 4.1 23.9 c -3.1 12.3 -3.1 12.4 -1.7 13 c 1.1 0.5 22.7 0.5 23.6 0 c 1.1 -0.6 1.5 -1.5 3.1 -8.1 c 2.4 -9.4 2.7 -8.6 -4 -8.6 c -6.5 0 -6.4 0.3 -2.5 -5.1 c 1.5 -2.2 5.6 -8 9.1 -12.9 c 3.5 -4.9 7.1 -10 7.9 -11.2 c 0.9 -1.2 2.3 -3.1 3.1 -4.3 c 2 -3 7.8 -11 8.9 -12.3 c 0.9 -1.1 1.2 -1.2 1.4 -0.7 Z m 69.3 26.8 c 5.2 1.6 7.8 6.2 6.8 11.9 c -1.7 9.3 -4.4 18.2 -6.2 20.4 c -4.2 5.2 -6.2 5.7 -24.7 5.7 c -11 0 -14.1 0.1 -14.4 0.3 c -0.3 0.2 -0.8 1.8 -1.6 4.9 c -1.8 7.1 -0.9 6.5 -10.3 6.5 c -10.3 0 -9.6 2.4 -4.8 -17.5 c 8.4 -34.5 7.6 -31.7 9.3 -32.4 c 1.2 -0.5 44.4 -0.3 46 0.2 Z m -70.4 5.3 c 0.1 0.3 0.5 2 0.7 3.8 c 0.3 1.8 0.9 5.5 1.3 8.2 c 1.3 7.5 4.1 25 4.6 28.2 c 0.2 1.6 0.5 3 0.5 3 c 0.4 0.6 -0.7 1.2 -2.4 1.2 c -2.5 0 -2.7 0.3 -3.4 3.7 c -0.3 1.5 -0.9 4 -1.2 5.8 c -2.1 9.2 -3.6 16 -6.6 29.1 c -4.2 18.6 -2.6 16.4 -11.5 16.4 c -8.1 0 -8.5 -0.2 -7.7 -3.3 c 0.2 -0.8 0.9 -3.6 1.6 -6.2 c 0.6 -2.6 1.7 -6.9 2.4 -9.5 c 0.6 -2.6 1.8 -7.1 2.5 -10 c 2.3 -9.3 3.5 -13.8 4.6 -18 c 1.2 -4.3 2.7 -10.3 5.1 -19.4 c 0.8 -3 1.9 -7.4 2.5 -9.6 c 1.4 -5.4 2.7 -10.1 4.4 -17 c 1.7 -6.5 2.1 -7.4 2.6 -6.4 Z m -54.7 49.5 c 1 1 0.9 1.4 -1.1 9.6 c -3.2 13 -5.9 24 -5.9 24.6 c 0 1.6 -0.8 1.5 16 1.5 c 19.6 0 18 -0.7 16.2 6.7 c -1.3 5.4 -1.6 6.2 -2.4 6.9 c -1.1 0.9 -50.8 1 -51.9 0.1 c -1.1 -0.9 -1.4 0.4 6.7 -31.3 c 4.8 -18.9 4.5 -18 6.1 -18.5 c 2.1 -0.7 15.6 -0.4 16.3 0.4 Z m 82.2 -0.4 c 1.2 0.6 3 3.4 12.1 19.2 c 4.2 7.2 4 7.3 5.9 -0.9 c 4.2 -17.3 4.2 -17.4 5.2 -18.1 c 0.8 -0.6 14.2 -0.8 15.5 -0.3 c 1.7 0.7 1.8 0.3 -2.3 16.7 c -1.9 7.6 -4.2 17.1 -5.2 21 c -3.3 14.1 -2 12.6 -11.4 12.8 c -10.1 0.2 -8.4 1.5 -15.9 -11.8 c -6.6 -11.5 -8.6 -14.9 -9.1 -14.9 c -0.6 0 -0.3 -1 -4.2 14.5 c -3.5 13.7 -2 12.1 -11.8 12.1 c -9.7 0 -9.4 0.2 -8.2 -4.9 c 0.4 -1.6 1.2 -5 1.8 -7.5 c 0.6 -2.6 1.6 -6.5 2.2 -8.8 c 0.6 -2.3 1.9 -7.7 3 -12 c 3.9 -16.2 4.1 -16.6 5.9 -17.2 c 1.2 -0.4 15.6 -0.3 16.3 0.1 Z m 63.4 0.3 c 0.9 0.8 0.9 1.4 0.1 4.3 c -1.2 4.5 -3.5 14.1 -3.4 14.6 c 0.2 1.2 1.5 0.3 10.4 -7.9 c 1.2 -1.1 3.2 -2.9 4.4 -4 c 1.2 -1.1 3.4 -3 4.8 -4.3 c 3.9 -3.6 2.4 -3.3 13.7 -3.3 c 14.9 -0.1 15.4 -1.6 -5 14.8 c -6.7 5.4 -11.3 9.1 -11.7 9.6 c -1.1 1 -1.4 0.4 9 14.7 c 9.3 12.8 9.7 11.6 -3.9 11.5 c -11.4 -0.1 -10.2 0.3 -13.1 -4 c -7.2 -10.7 -7.3 -10.8 -8.9 -9.6 c -4.4 3.3 -4.8 3.9 -5.9 8 c -1.6 5.9 -0.8 5.5 -10.5 5.5 c -10 0 -9.4 0.5 -7.7 -6.6 c 0.6 -2.4 1.8 -7.3 2.7 -11 c 0.9 -3.7 2.9 -11.4 4.2 -17 c 3.6 -14.4 3.8 -15.1 5.3 -15.7 c 1.4 -0.6 14.7 -0.3 15.5 0.4 Z M 141.9 85.7 c -1.4 0.3 -4.3 10.5 -3.2 11.4 c 0.8 0.6 19.9 0.2 20.6 -0.4 c 1.8 -1.7 3.3 -9.6 2 -10.4 c -0.5 -0.3 -17.8 -0.8 -19.4 -0.5 Z');

/// The badges there are, in the order they are drawn (the relay's `specialBadges`).
const specialBadges = [
  SpecialBadge('team', 'Uplink team', 'Makes Uplink', uplinkLogoIcon, 'indigo'),
  SpecialBadge('founder', 'Founder', 'Here from the very start', Lucide.crown, 'amber'),
  SpecialBadge('bughunter', 'Bug hunter', 'Found and reported bugs', _bug, 'coral'),
  SpecialBadge('alpha', 'Alpha tester', 'Tried it before anyone else', Lucide.flaskConical, 'purple'),
  SpecialBadge('helper', 'Helper', 'Helps others find their way', Lucide.sparkles, 'teal'),
  SpecialBadge('supporter', 'Supporter', 'Supports Uplink', _heart, 'rose'),
];

/// The badge with this id; null for one this build doesn't know.
SpecialBadge? specialBadge(String id) => specialBadges.where((b) => b.id == id).firstOrNull;

/// [ids] in the order [specialBadges] draws them, unknown ones left out.
List<SpecialBadge> specialBadgesOf(Iterable<String> ids) => [for (final b in specialBadges) if (ids.contains(b.id)) b];

/// Who has which badge, as the relay last said with its verified-number answer: by `i:<id>` and `u:<username>`.
class SpecialBadges extends ChangeNotifier {
  SpecialBadges() {
    Me.onSpecial ??= (ids, names, byId, byName, showById, showByName) =>
        instance.heard(ids: ids, names: names, byId: byId, byName: byName, showById: showById, showByName: showByName);
  }

  static SpecialBadges instance = SpecialBadges();

  final Map<String, List<String>> _known = {};

  /// What the relay said of [ids] and [names] it was asked of: those with badges, and none for the rest.
  void heard({
    required List<String> ids,
    required List<String> names,
    Map<String, List<String>> byId = const {},
    Map<String, List<String>> byName = const {},
    Map<String, String> showById = const {},
    Map<String, String> showByName = const {},
  }) {
    var changed = false;
    void show(String key, String? now) {
      if (_shown[key] != now) changed = true;
      if (now == null) {
        _shown.remove(key);
      } else {
        _shown[key] = now;
      }
    }

    for (final i in ids) {
      show('i:$i', showById[i]);
    }
    for (final n in names) {
      show('u:${n.toLowerCase()}', showByName[n.toLowerCase()]);
    }
    void put(String key, List<String> now) {
      final had = _known[key];
      if (had == null || had.join(',') != now.join(',')) changed = true;
      _known[key] = now;
    }

    for (final i in ids) {
      put('i:$i', byId[i] ?? const []);
    }
    for (final n in names) {
      put('u:${n.toLowerCase()}', byName[n.toLowerCase()] ?? byName[n] ?? const []);
    }
    if (changed) notifyListeners();
  }

  /// The one badge each shows beside their name, as the relay said: by `i:<id>` and `u:<username>`.
  final Map<String, String> _shown = {};

  /// The badge [id] (or the person with [username]) shows beside their name: the one they chose, else their highest;
  /// this person's own for [me]. Null for none.
  SpecialBadge? shownOf(String id, {String? username, bool me = false}) {
    final all = of(id, username: username, me: me);
    if (all.isEmpty) return null;
    final u = username == null || username.isEmpty ? null : 'u:${username.toLowerCase()}';
    final chosen = me ? Me.instance.showcase : (_shown['i:$id'] ?? (u == null ? null : _shown[u]));
    return all.where((b) => b.id == chosen).firstOrNull ?? all.first;
  }

  /// The badges [id] (or the person with [username]) has, as far as is known; this person's own for [me].
  List<SpecialBadge> of(String id, {String? username, bool me = false}) {
    if (me) return specialBadgesOf(Me.instance.special);
    final u = username == null || username.isEmpty ? null : 'u:${username.toLowerCase()}';
    return specialBadgesOf({...?_known['i:$id'], if (u != null) ...?_known[u]});
  }

  @visibleForTesting
  void reset() {
    _known.clear();
    _shown.clear();
  }
}

/// The one badge a person shows beside their name (their choice, else their highest), its icon; nothing where they have
/// none (Matt, 2026-11-20: "allow the user to choose one badge to showcase next to their names don't show them all").
class SpecialBadgeMarks extends StatelessWidget {
  const SpecialBadgeMarks({super.key, required this.id, this.username, this.me = false, this.size = 14});
  final String id;
  final String? username;
  final bool me;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([SpecialBadges.instance, if (me) Me.instance]),
      builder: (context, _) {
        final b = SpecialBadges.instance.shownOf(id, username: username, me: me);
        if (b == null) return const SizedBox.shrink();
        final t = context.tokens;
        return Padding(
          key: ValueKey('special-${b.id}-$id'),
          padding: EdgeInsetsDirectional.only(start: t.space(1)),
          // Named in a tip on a computer, with what it is for (GMFB-126, tintin: "on hover add tooltip to display what does
          // that icon mean").
          child: HoverTip(message: b.about.isEmpty ? b.name : '${b.name}\n${b.about}', child: Semantics(label: b.name, child: AppIcon(b.icon, size: size, color: PluginHues.of(t, b.hue).accent))),
        );
      },
    );
  }
}

/// A badge as a chip, named, for a profile card and the admin page: its icon on its colour's wash, and its name.
class SpecialBadgeChip extends StatelessWidget {
  const SpecialBadgeChip({super.key, required this.badge, this.on = true});
  final SpecialBadge badge;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hues = PluginHues.of(t, badge.hue);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: t.space(1)),
      decoration: BoxDecoration(
        color: on ? hues.wash : const Color(0x00000000),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: on ? hues.accent.withValues(alpha: 0.4) : t.color('app-rule')),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        AppIcon(badge.icon, size: 14, color: on ? hues.accent : t.color('app-ink-3')),
        SizedBox(width: t.space(1)),
        Text(badge.name, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: on ? t.color('app-ink') : t.color('app-ink-3'))),
      ]),
    );
  }
}
