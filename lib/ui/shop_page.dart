/// The shop (Matt, 2026-11-30: "work on a shop area in the app that can be accessed from the profile page via a CTA
/// button, include the upcoming name effects we're working on ... for sale via stardust names should be about 500
/// stardust"): every piece of the catalog with a price (lib/me/cosmetics.dart, Cosmetic.price), shown as it would look
/// on you, bought with Stardust (Me.buy: the relay takes its own price and keeps what you own), then put on from here
/// or from Profile › Look. Name effects, the decorations round your picture and the effects over your card (Matt,
/// 2026-12-01, the shader ones: lib/ui/shader_cosmetics.dart), laid out as a marketplace (Matt, 2026-12-01: "rework the
/// store to be more like a marketplace"): a featured piece at the top, chips for each kind and for what is yours, and
/// each kind a grid of cards, every piece playing as it would on you, a press opening it large.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../me/cosmetics.dart';
import '../me/me.dart';
import 'common.dart';
import 'cosmetics_picker.dart' show wear;
import 'cosmetics_ui.dart';
import 'name_tags.dart' show NameTag;
import 'profile_card.dart' show ProfileFace;
import 'souls.dart' show SoulFlame, soulsCount;
import '../store_build.dart';
import '../stardust/stardust_here.dart';
import '../stardust/stardust_v2.dart';

/// The call to the shop on the profile page: your Stardust, and a press into the shop.
class ShopCta extends StatelessWidget {
  const ShopCta({super.key, this.onOpen});

  /// What a press does, where the shop must open some other way (from a sheet that closes first); into the shop over
  /// this page otherwise.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    // No shop in the App Store build (lib/store_build.dart).
    if (StoreBuild.on) return const SizedBox.shrink();
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Me.instance,
      builder: (context, _) => GlacierPressable(
        key: const ValueKey('profile-shop'),
        onPressed: onOpen ?? () => push<void>(context, (_) => const ShopPage()),
        semanticLabel: '${'Shop'.t}, ${soulsCount(Me.instance.souls)} ${'Stardust'.t}',
        builder: (context, state) => Container(
          padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(3)),
          decoration: BoxDecoration(
            color: t.color(state.pressed ? 'app-ink-2' : 'app-ink'),
            borderRadius: BorderRadius.circular(t.radius('full')),
          ),
          child: Row(children: [
            const SoulFlame(size: 22),
            SizedBox(width: t.space(3)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Tr('Shop', style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-paper'))),
                Tr('Spend your Stardust on name effects', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-paper-3'))),
              ]),
            ),
            Text(soulsCount(Me.instance.souls), style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-paper'))),
            SizedBox(width: t.space(2)),
            AppIcon(Lucide.chevronRight, size: 18, color: t.color('app-paper-3')),
          ]),
        ),
      ),
    );
  }
}

/// The kinds sold, in the order the shop shows them, each with its key, its heading and what it is (in the app's
/// language).
List<(CosmeticKind, String, String, String)> get _kinds => [
      (CosmeticKind.name, 'shop-names', 'Name effects'.t, 'Your name, moving, wherever people see it: in chats, on your profile and in members lists.'.t),
      (CosmeticKind.decoration, 'shop-decorations', 'Profile picture borders'.t, 'Round your picture on your profile card and by your messages in chats.'.t),
      (CosmeticKind.effect, 'shop-effects', 'Profile effects'.t, 'Over your whole profile card. Each plays for a while, settles, and comes back.'.t),
      (CosmeticKind.nameplate, 'shop-nameplates', 'Nameplates'.t, 'A plate behind your name in members lists, with a badge of its own and an effect round it.'.t),
      (CosmeticKind.frame, 'shop-frames', 'Profile frames'.t, 'Round your whole profile card, wherever someone opens it.'.t),
    ];

/// What the shop is showing: every kind, one kind, or what is yours.
enum _Filter { all, names, decorations, effects, nameplates, frames, yours }

/// A piece's key in the shop: a name effect's by its id, the other kinds' by kind too, since ids are shared (a Nebula
/// name and a Nebula effect).
String _keyOf(Cosmetic c) => c.kind == CosmeticKind.name ? c.id : '${c.kind.wire}-${c.id}';

/// The shop itself.
class ShopPage extends StatefulWidget implements UsagePage {
  const ShopPage({super.key});

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'shop';

  @override
  State<ShopPage> createState() => _ShopPageState();
}

class _ShopPageState extends State<ShopPage> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GhostPage(
      title: 'Shop'.t,
      body: ListenableBuilder(
        listenable: Me.instance,
        builder: (context, _) {
          final me = Me.instance;
          // What's sold to this person, by kind: a piece of a pack they lack is not, though it has a price.
          final sold = [for (final c in CosmeticCatalog.forSale) if (c.pack == null || c.pack!.heldBy(me.held)) c];
          List<Cosmetic> of(CosmeticKind kind) => [for (final c in sold) if (c.kind == kind) c];
          final yours = [for (final c in sold) if (c.openTo(me.held)) c];
          // The featured piece: one of the newest kinds, a different one each day, one not yet yours where there is.
          final newest = [for (final c in sold) if (c.kind != CosmeticKind.name) c];
          final pool = newest.where((c) => !c.openTo(me.held)).toList();
          final from = pool.isNotEmpty ? pool : (newest.isNotEmpty ? newest : sold);
          final day = DateTime.now().difference(DateTime(2026)).inDays;
          final featured = from.isEmpty ? null : from[day % from.length];
          final pad = t.space(4);
          final grid = SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: t.lenOf('12rem'), mainAxisSpacing: t.space(3), crossAxisSpacing: t.space(3), childAspectRatio: 0.72);
          Widget section(String key, String title, String about, List<Cosmetic> pieces) => SliverMainAxisGroup(slivers: [
                SliverPadding(
                  padding: EdgeInsetsDirectional.fromSTEB(pad, t.space(6), pad, t.space(3)),
                  sliver: SliverToBoxAdapter(
                    child: Column(key: ValueKey(key), crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(title, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink')))),
                        Text('{n} items'.tf({'n': '${pieces.length}'}), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
                      ]),
                      SizedBox(height: t.space(1)),
                      Text(about, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4)),
                    ]),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsetsDirectional.symmetric(horizontal: pad),
                  sliver: SliverGrid.builder(gridDelegate: grid, itemCount: pieces.length, itemBuilder: (context, i) => _ShopCard(piece: pieces[i])),
                ),
              ]);
          return CustomScrollView(
            key: const ValueKey('shop-page'),
            slivers: [
              SliverPadding(
                padding: EdgeInsetsDirectional.fromSTEB(pad, t.space(3), pad, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _Balance(souls: me.souls),
                    if (featured != null) ...[SizedBox(height: t.space(4)), _Featured(piece: featured)],
                    SizedBox(height: t.space(4)),
                    // The kinds, and what is yours.
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final (f, label) in [(_Filter.all, 'All'.t), (_Filter.names, 'Name effects'.t), (_Filter.decorations, 'Picture borders'.t), (_Filter.effects, 'Profile effects'.t), (_Filter.nameplates, 'Nameplates'.t), (_Filter.frames, 'Profile frames'.t), (_Filter.yours, 'Yours'.t)])
                          Padding(
                            padding: EdgeInsetsDirectional.only(end: t.space(2)),
                            child: _Chip(key: ValueKey('shop-filter-${f.name}'), label: label, on: _filter == f, onPressed: () => setState(() => _filter = f)),
                          ),
                      ]),
                    ),
                  ]),
                ),
              ),
              if (sold.isEmpty)
                SliverPadding(
                  padding: EdgeInsets.all(pad),
                  sliver: SliverToBoxAdapter(
                    child: Row(key: const ValueKey('shop-soon'), children: [
                      AppIcon(Lucide.sparkles, size: 20, color: t.color('app-ink-2')),
                      SizedBox(width: t.space(3)),
                      Expanded(child: Tr('New pieces are on their way. Check back soon.', style: pageText(t, t.fontSize('md'), color: t.color('app-ink-2')))),
                    ]),
                  ),
                )
              else if (_filter == _Filter.yours)
                yours.isEmpty
                    ? SliverPadding(
                        padding: EdgeInsets.all(pad),
                        sliver: SliverToBoxAdapter(child: Tr('Nothing here is yours yet. What you buy shows up here.', key: const ValueKey('shop-yours-none'), style: pageText(t, t.fontSize('md'), color: t.color('app-ink-2')))),
                      )
                    : section('shop-yours', 'Yours'.t, 'Put any of them on here or in Profile › Look.'.t, yours)
              else
                for (final (kind, key, title, about) in _kinds)
                  if ((_filter == _Filter.all || _filter == {CosmeticKind.name: _Filter.names, CosmeticKind.decoration: _Filter.decorations, CosmeticKind.effect: _Filter.effects, CosmeticKind.nameplate: _Filter.nameplates, CosmeticKind.frame: _Filter.frames}[kind]) && of(kind).isNotEmpty)
                    section(key, title, about, of(kind)),
              SliverToBoxAdapter(child: SizedBox(height: t.space(8) + MediaQuery.paddingOf(context).bottom)),
            ],
          );
        },
      ),
    );
  }
}

/// Your Stardust, at the top of the shop.
class _Balance extends StatelessWidget {
  const _Balance({required this.souls});
  final int souls;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      key: const ValueKey('shop-stardust'),
      padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(3)),
      decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('xl'))),
      child: Row(children: [
        const SoulFlame(size: 26),
        SizedBox(width: t.space(3)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('${soulsCount(souls)} ${'Stardust'.t}', style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink'))),
            Tr('Earned from bug bounties and given by friends. Spend it here.', style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-2'), height: 1.4)),
          ]),
        ),
      ]),
    );
  }
}

/// A kind or what is yours, to show.
class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.on, required this.onPressed});
  final String label;
  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlacierPressable(
      onPressed: onPressed,
      semanticLabel: label,
      builder: (context, state) => Container(
        padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
        decoration: BoxDecoration(
          color: on ? t.color('app-ink') : t.color(state.pressed || state.hovered ? 'app-paper-3' : 'app-paper-2'),
          borderRadius: BorderRadius.circular(t.radius('full')),
        ),
        child: Text(label, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: on ? t.color('app-paper') : t.color('app-ink-2'))),
      ),
    );
  }
}

/// [piece] as it would look on you: your name in it, your picture in it, or a small card with it over it.
class _Look extends StatelessWidget {
  const _Look({required this.piece, this.large = false});
  final Cosmetic piece;
  final bool large;

  /// The id [piece] is drawn as: as you wear it once it's yours ([Me.wornIdOf]), whole ([Cosmetic.shownId]) till then.
  static String idOf(Cosmetic piece) => piece.openTo(Me.instance.held) ? Me.instance.wornIdOf(piece) : piece.shownId;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = Me.instance;
    final c = piece;
    return LayoutBuilder(builder: (context, box) {
      final side = math.min(box.maxWidth, box.maxHeight);
      switch (c.kind) {
        case CosmeticKind.decoration:
          final face = side * 0.56;
          return Center(child: DressedFace(size: face, cosmetics: Cosmetics.none.withKind(c.kind, idOf(c)), face: ProfileFace(name: me.shownName, picture: me.pictureSharp, size: face)));
        case CosmeticKind.effect:
          // A small profile card: a face and lines for its words, the effect over all of it.
          final w = math.min(box.maxWidth, box.maxHeight * 0.78), h = w / 0.78;
          final face = w * 0.26;
          return Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(t.radius('lg')),
              child: SizedBox(
                width: w,
                height: h,
                child: Stack(children: [
                  Positioned.fill(child: ColoredBox(color: t.color('app-paper'))),
                  Positioned(left: w * 0.1, top: h * 0.12, child: ProfileFace(name: me.shownName, picture: me.pictureSharp, size: face)),
                  for (final (top, width) in [(0.44, 0.62), (0.54, 0.42), (0.68, 0.8), (0.78, 0.8)])
                    Positioned(
                      left: w * 0.1,
                      top: h * top,
                      child: Container(width: w * width, height: h * 0.05, decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(h))),
                    ),
                  Positioned.fill(child: ProfileEffectLayer(id: c.id)),
                ]),
              ),
            ),
          );
        case CosmeticKind.frame:
          // A small card in the frame, with room round it for all of the frame.
          final w = side * 0.5, h = w * 1.3;
          return Center(
            child: Padding(
              padding: CardFrame.reachOf(c.id, w),
              child: CardFrame(
                id: idOf(c),
                child: Container(
                  width: w,
                  height: h,
                  padding: EdgeInsets.all(w * 0.09),
                  alignment: Alignment.topLeft,
                  decoration: BoxDecoration(color: t.color('app-paper'), borderRadius: BorderRadius.circular(t.radius('lg')), border: Border.all(color: t.color('app-rule'))),
                  child: ProfileFace(name: me.shownName, picture: me.pictureSharp, size: w * 0.3),
                ),
              ),
            ),
          );
        case CosmeticKind.nameplate:
          // Your own name on the plate, as wide as the card lets it be.
          final name = me.shownName.isEmpty ? c.label : me.shownName;
          return Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: t.space(1)),
              child: FittedBox(fit: BoxFit.scaleDown, child: NameTag(name, id: idOf(c), style: pageText(t, large ? t.fontSize('xl') : t.fontSize('md'), weight: 'bold'))),
            ),
          );
        default:
          final name = me.shownName.isEmpty ? c.label : me.shownName;
          return Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: t.space(2)),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: NameEffectText(name, id: c.id, style: pageText(t, large ? t.fontSize('2xl') : t.fontSize('lg'), weight: 'bold', color: t.color('app-ink'))),
              ),
            ),
          );
      }
    });
  }
}

/// What a piece's button says and does for this person: Buy, Put on once it's theirs, Level up while it's worn and
/// has a level they haven't bought, or Worn; with the level they have of it (0 for none) and the next one's. On an
/// iPhone nothing is bought with Stardust (lib/stardust/stardust_here.dart): no Buy, no Level up, and [label] is ''
/// for a piece that isn't theirs.
({String label, bool worn, bool mine, int level, int? next}) _stateOf(Cosmetic c) {
  final me = Me.instance;
  final mine = c.openTo(me.held);
  final worn = c.isWorn(me.cosmetics.of(c.kind));
  final level = c.levelIn(me.held);
  final buys = StardustHere.spends;
  final next = buys && mine && c.levels.isNotEmpty && level < c.topLevel ? level + 1 : null;
  return (label: worn ? (next != null ? 'Level up'.t : 'Worn'.t) : (mine ? 'Put on'.t : (buys ? 'Buy'.t : '')), worn: worn, mine: mine, level: level, next: next);
}

/// Says how a buying went wrong: the relay's words, or the shop's own.
void _sayProblem(BuildContext context, Object e) {
  if (!context.mounted) return;
  final words = switch (e) {
    MeError(:final message) => message,
    StardustSpendError(:final message) => message,
    _ => 'The shop couldn\'t sell that just now.'.t,
  };
  toast(context, words, tone: GlacierToastTone.danger);
}

/// What level [n] of [c] adds to it, for whoever levels it up; null where nothing is said of it.
String? levelAdds(Cosmetic c, int n) => switch ((c.kind, c.id)) {
      (CosmeticKind.nameplate, 'galaxy') => switch (n) {
          1 => 'The galaxy plate in its frame.'.t,
          2 => 'Adds silver rails along its top and foot.'.t,
          3 => 'Adds the orb at its end.'.t,
          4 => 'Adds the wings.'.t,
          5 => 'Adds stars sparkling round it.'.t,
          _ => null,
        },
      (CosmeticKind.decoration, 'lotus') => switch (n) {
          1 => 'A galaxy cradle under the chin.'.t,
          2 => 'Adds a silver rail along the cradle.'.t,
          3 => 'Adds the core at its heart.'.t,
          4 => 'Adds the wings.'.t,
          5 => 'Adds stars sparkling round it.'.t,
          _ => null,
        },
      (CosmeticKind.decoration, 'orbit') => switch (n) {
          1 => 'A galaxy ring round your picture.'.t,
          2 => 'Adds silver rails along the ring.'.t,
          3 => 'Adds the core at its foot.'.t,
          4 => 'Adds an orbit circling it.'.t,
          5 => 'Adds stars sparkling round it.'.t,
          _ => null,
        },
      (CosmeticKind.nameplate, 'orbit') => switch (n) {
          1 => 'The galaxy plate.'.t,
          2 => 'Adds silver rails along its top and foot.'.t,
          3 => 'Adds the core at its end.'.t,
          4 => 'Adds an orbit circling it.'.t,
          5 => 'Adds stars sparkling round it.'.t,
          _ => null,
        },
      (CosmeticKind.frame, 'star-spine') => switch (n) {
          1 => 'The galaxy down your card\'s edge.'.t,
          2 => 'Adds the galaxy round the whole card.'.t,
          3 => 'Adds the core at its top.'.t,
          4 => 'Adds the wings.'.t,
          5 => 'Adds stars sparkling round it.'.t,
          _ => null,
        },
      _ => null,
    };

/// Takes [c], which is theirs, up a level (asked first where [ask]): the relay takes that level's price and keeps it as
/// theirs. Worn, it is worn at the new level at once. Says how it went.
Future<void> levelUp(BuildContext context, Cosmetic c, {bool ask = true}) async {
  final me = Me.instance;
  final level = c.levelIn(me.held);
  final price = c.priceOfLevel(level);
  if (level < 1 || price == null || !StardustHere.spends) return;
  if (me.souls < price) {
    toast(context, 'You need {n} more Stardust for that.'.tf({'n': soulsCount(price - me.souls)}));
    return;
  }
  if (ask) {
    var sure = false;
    await showChoices(
      context,
      title: 'Take {name} to level {n} for {price} Stardust?'.tf({'name': c.label, 'n': '${level + 1}', 'price': soulsCount(price)}),
      choices: [
        Choice('Level up'.t, Lucide.sparkles, () => sure = true),
        Choice('Not now'.t, Lucide.x, () {}),
      ],
    );
    if (!sure || !context.mounted) return;
  }
  try {
    final done = await buyWithStardust(c.levelItem(level + 1), price);
    if (!done.done) {
      if (context.mounted) toast(context, 'Signed and on its way. It\'s yours once Monad makes it final, in a few seconds.'.t);
      return;
    }
    if (c.isWorn(me.cosmetics.of(c.kind))) wear(me.cosmetics.withKind(c.kind, me.wornIdOf(c)));
    if (context.mounted) toast(context, '{name} is level {n} now.'.tf({'name': c.label, 'n': '${level + 1}'}));
  } catch (e) {
    if (context.mounted) _sayProblem(context, e);
  }
}

/// Buys [c] (asked first where [ask]): the relay takes its price and keeps it as theirs. Says how it went.
Future<void> _buy(BuildContext context, Cosmetic c, {bool ask = true}) async {
  final me = Me.instance;
  final price = c.price ?? 0;
  if (!StardustHere.spends) return;
  if (me.souls < price) {
    toast(context, 'You need {n} more Stardust for that.'.tf({'n': soulsCount(price - me.souls)}));
    return;
  }
  if (ask) {
    var sure = false;
    await showChoices(
      context,
      title: 'Buy {name} for {price} Stardust?'.tf({'name': c.label, 'price': soulsCount(price)}),
      choices: [
        Choice('Buy'.t, Lucide.sparkles, () => sure = true),
        Choice('Not now'.t, Lucide.x, () {}),
      ],
    );
    if (!sure || !context.mounted) return;
  }
  try {
    final done = await buyWithStardust(c.shopId, price);
    if (context.mounted) toast(context, done.done ? 'It\'s yours: put it on here or in Profile › Look.'.t : 'Signed and on its way. It\'s yours once Monad makes it final, in a few seconds.'.t);
  } catch (e) {
    if (context.mounted) _sayProblem(context, e);
  }
}

/// [c] large, in a sheet: how it looks on you, what it is, and Buy or Put on.
Future<void> _open(BuildContext context, Cosmetic c) {
  final t = context.tokens;
  final s = _stateOf(c);
  final kind = _kinds.firstWhere((k) => k.$1 == c.kind);
  return showChoices(
    context,
    header: Padding(
      key: ValueKey('shop-open-${_keyOf(c)}'),
      padding: EdgeInsets.fromLTRB(t.space(2), t.space(2), t.space(2), t.space(2)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: t.lenOf('14rem'),
          decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('lg'))),
          child: _Look(piece: c, large: true),
        ),
        SizedBox(height: t.space(3)),
        Text(c.label, style: pageText(t, t.fontSize('xl'), weight: 'bold', color: t.color('app-ink'))),
        SizedBox(height: t.space(1)),
        Text(kind.$4, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4)),
        if (c.levels.isNotEmpty) ...[
          SizedBox(height: t.space(3)),
          _Levels(piece: c),
        ],
      ]),
    ),
    choices: [
      if (!s.mine && StardustHere.spends) Choice('Buy for {price} Stardust'.tf({'price': soulsCount(c.price ?? 0)}), Lucide.sparkles, () => _buy(context, c, ask: false)),
      if (s.mine && !s.worn) Choice('Put on'.t, Lucide.check, () => wear(Me.instance.cosmetics.withKind(c.kind, Me.instance.wornIdOf(c)))),
      if (s.next case final n?)
        Choice('Level up to {n} for {price} Stardust'.tf({'n': '$n', 'price': soulsCount(c.priceOfLevel(s.level) ?? 0)}), Lucide.chevronsUp, () => levelUp(context, c, ask: false)),
      Choice(s.worn ? 'Close'.t : 'Not now'.t, Lucide.x, () {}),
    ],
  );
}

/// One piece for sale, as a card: how it looks on you, its name and kind, its price, and Buy (or Put on once it's yours,
/// or Worn). A press anywhere else opens it large.
class _ShopCard extends StatefulWidget {
  const _ShopCard({required this.piece});
  final Cosmetic piece;

  @override
  State<_ShopCard> createState() => _ShopCardState();
}

class _ShopCardState extends State<_ShopCard> {
  bool _busy = false;

  Future<void> _press() async {
    final c = widget.piece;
    final s = _stateOf(c);
    if (s.worn && s.next == null) return;
    if (s.mine && !s.worn) return wear(Me.instance.cosmetics.withKind(c.kind, Me.instance.wornIdOf(c)));
    setState(() => _busy = true);
    try {
      await (s.mine ? levelUp(context, c) : _buy(context, c));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = widget.piece;
    final key = _keyOf(c);
    final s = _stateOf(c);
    final action = (s.worn && s.next == null) || _busy ? null : _press;
    // The price shown: the piece's till it's theirs, then while worn the next level's.
    final price = !s.mine ? c.price : (s.worn && s.next != null ? c.priceOfLevel(s.level) : null);
    return GlacierPressable(
      key: ValueKey('shop-item-$key'),
      onPressed: () => _open(context, c),
      semanticLabel: '${c.label}, ${s.mine ? 'Yours'.t : '${soulsCount(c.price ?? 0)} ${'Stardust'.t}'}${s.mine && c.levels.isNotEmpty ? ', ${'Level {n}'.tf({'n': '${s.level}'})}' : ''}',
      builder: (context, state) => Container(
        padding: EdgeInsets.all(t.space(2)),
        decoration: BoxDecoration(
          color: t.color(state.pressed || state.hovered ? 'app-paper-3' : 'app-paper-2'),
          borderRadius: BorderRadius.circular(t.radius('xl')),
          border: Border.all(color: s.worn ? t.color('app-ink') : t.color('app-rule'), width: s.worn ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: t.color('app-paper'), borderRadius: BorderRadius.circular(t.radius('lg'))),
              child: Stack(children: [
                Positioned.fill(child: _Look(piece: c)),
                if (s.mine)
                  PositionedDirectional(
                    top: t.space(1),
                    end: t.space(1),
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: 2),
                      decoration: BoxDecoration(color: t.color('app-ink'), borderRadius: BorderRadius.circular(t.radius('full'))),
                      child: Text((s.worn ? 'Worn' : 'Yours').t, style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-paper'))),
                    ),
                  ),
                if (s.mine && c.levels.isNotEmpty)
                  PositionedDirectional(
                    key: ValueKey('shop-level-$key'),
                    top: t.space(1),
                    start: t.space(1),
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: 2),
                      decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.radius('full'))),
                      child: Text('Level {n}'.tf({'n': '${s.level}'}), style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-ink'))),
                    ),
                  ),
              ]),
            ),
          ),
          SizedBox(height: t.space(2)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.space(1)),
            child: Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink'))),
          ),
          SizedBox(height: t.space(1)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.space(1)),
            child: Row(children: [
              if (price != null) ...[
                const SoulFlame(size: 13),
                const SizedBox(width: 3),
                Text(soulsCount(price), key: ValueKey('shop-price-$key'), style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
              ],
              const Spacer(),
              if (s.label.isNotEmpty) GlacierPressable(
                key: ValueKey('shop-action-$key'),
                onPressed: action,
                semanticLabel: '${s.label} ${c.label}',
                builder: (context, state) => Container(
                  padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1)),
                  decoration: BoxDecoration(
                    color: action == null ? t.color('app-paper-3') : t.color(state.pressed ? 'app-ink-2' : 'app-ink'),
                    borderRadius: BorderRadius.circular(t.radius('full')),
                  ),
                  child: Text(s.label, style: pageText(t, t.fontSize('xs'), weight: 'bold', color: action == null ? t.color('app-ink-3') : t.color('app-paper'))),
                ),
              ),
            ]),
          ),
          SizedBox(height: t.space(1)),
        ]),
      ),
    );
  }
}

/// The featured piece, wide at the top of the shop: how it looks on you, what it is, its price, and Buy.
class _Featured extends StatelessWidget {
  const _Featured({required this.piece});
  final Cosmetic piece;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = piece;
    final s = _stateOf(c);
    final kind = _kinds.firstWhere((k) => k.$1 == c.kind);
    return GlacierPressable(
      key: const ValueKey('shop-featured'),
      onPressed: () => _open(context, c),
      semanticLabel: '${'Featured'.t}: ${c.label}',
      builder: (context, state) => Container(
        height: t.lenOf('10rem'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(t.radius('xl')),
          gradient: LinearGradient(begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd, colors: [c.accent.withValues(alpha: 0.28), (c.second ?? c.accent).withValues(alpha: 0.12)]),
          border: Border.all(color: t.color('app-rule')),
        ),
        child: Row(children: [
          AspectRatio(aspectRatio: 1, child: Padding(padding: EdgeInsets.all(t.space(2)), child: _Look(piece: c, large: true))),
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(0, t.space(4), t.space(4), t.space(4)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Tr('Featured', style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-ink-2'))),
                SizedBox(height: t.space(1)),
                Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xl'), weight: 'bold', color: t.color('app-ink'))),
                Text(kind.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
                SizedBox(height: t.space(3)),
                Row(children: [
                  if (!s.mine) ...[
                    const SoulFlame(size: 16),
                    const SizedBox(width: 4),
                    Text(soulsCount(c.price ?? 0), style: pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink'))),
                    SizedBox(width: t.space(3)),
                  ],
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1)),
                    decoration: BoxDecoration(color: t.color('app-ink'), borderRadius: BorderRadius.circular(t.radius('full'))),
                    child: Text(s.mine ? s.label : 'Take a look'.t, style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-paper'))),
                  ),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// A piece's levels, one under another (Matt, 2026-12-02: "have them start at level 1 where it's just the galaxy
/// frame, then level 2 gets the top and bottom silver bits, level 3 gets the dot and level 4 gets the wings, level 5
/// gets the additional star sparkles, have the badge cost additional stardust to level up"): each drawn with your name
/// as it would be at that level, what it adds, and its price, or a tick where it's yours.
class _Levels extends StatelessWidget {
  const _Levels({required this.piece});
  final Cosmetic piece;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = Me.instance;
    final c = piece;
    final level = c.levelIn(me.held);
    final picked = level > 0 ? me.choicesFor(c) : [for (final ch in c.choices) ch.options.first.$1];
    final name = me.shownName.isEmpty ? c.label : me.shownName;
    return Column(key: ValueKey('shop-levels-${c.id}'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var n = 1; n <= c.topLevel; n++)
        Padding(
          padding: EdgeInsets.only(bottom: t.space(2)),
          child: Row(children: [
            SizedBox(
              width: t.lenOf('7rem'),
              height: c.kind == CosmeticKind.decoration || c.kind == CosmeticKind.frame ? t.lenOf('4rem') : t.lenOf('2.25rem'),
              child: c.kind == CosmeticKind.frame
                  // A small card in the frame as it would be at that level.
                  ? Center(
                      child: Padding(
                        padding: CardFrame.reachOf(c.id, t.lenOf('2rem')),
                        child: CardFrame(
                          id: c.wornId(level: n, picked: picked),
                          child: Container(width: t.lenOf('2rem'), height: t.lenOf('2.6rem'), decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.radius('sm')))),
                        ),
                      ),
                    )
                  : c.kind == CosmeticKind.decoration
                  // The frame round your face as it would be at that level.
                  ? Center(child: DressedFace(size: t.lenOf('2.75rem'), cosmetics: Cosmetics.none.withKind(c.kind, c.wornId(level: n, picked: picked)), face: ProfileFace(name: me.shownName, picture: me.pictureSharp, size: t.lenOf('2.75rem'))))
                  : FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: NameTag(name, id: c.wornId(level: n, picked: picked), style: pageText(t, t.fontSize('sm'), weight: 'bold'))),
            ),
            SizedBox(width: t.space(3)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Level {n}'.tf({'n': '$n'}), style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
                if (levelAdds(c, n) case final adds?) Text(adds, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-2'))),
              ]),
            ),
            if (n <= level)
              AppIcon(Lucide.check, size: 16, color: t.color('app-ink-2'))
            else ...[
              const SoulFlame(size: 13),
              const SizedBox(width: 3),
              Text(soulsCount((n == 1 ? c.price : c.priceOfLevel(n - 1)) ?? 0), style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
            ],
          ]),
        ),
    ]);
  }
}
