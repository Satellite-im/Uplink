import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../friends/buddies.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../me/cosmetics.dart';
import '../me/me.dart';
import '../sms.dart' show Sms;
import '../voice/channels.dart';
import 'common.dart';
import 'circles/circle_picture.dart' show pickBannerPicture;
import 'cosmetics_ui.dart';
import 'name_tags.dart' show NameTag;
import 'profile_card.dart' show ProfileFace;
import 'shell.dart' show AppShell, ShellAside;
import 'shop_page.dart';
import 'thread_aside.dart' show ThreadPlace, threadPlaceOf;
import '../l10n/words.dart';

/// Profile › Look (GMFB-34): what your profile wears, each kind a row opening its pieces, with how you look now at the
/// top: your face dressed, your name in its effect, over your banner.
class CosmeticsSection extends StatelessWidget {
  const CosmeticsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final me = Me.instance;
    return ListenableBuilder(
      listenable: me,
      builder: (context, _) {
        final c = me.cosmetics;
        return PaneSection(
          title: 'Look',
          description: const Tr('Dress your profile. Friends and people in your spaces see it on your profile card.'),
          children: [
            SettingRowBox(child: _Preview(cosmetics: c, name: me.shownName, picture: me.pictureOwn, banner: me.banner)),
            // Every kind a profile wears, always: one whose pieces are all in packs this person hasn't been given shows
            // them locked, so a pack can add frames, borders and name effects that everyone sees.
            for (final kind in CosmeticKind.worn)
              SettingRow(
                key: ValueKey('look-${kind.name}'),
                icon: AppIcon(_iconOf(kind), size: 18),
                label: kind.label,
                value: Text(kind == CosmeticKind.banner && me.banner.isNotEmpty ? 'Your picture' : (CosmeticCatalog.find(kind, c.of(kind))?.label ?? 'None')),
                onPress: () => openLookAside(context, kind: kind) || _pushPicker(context, kind),
              ),
            if (!c.isEmpty || me.banner.isNotEmpty)
              SettingRow(
                icon: AppIcon(Lucide.x, size: 18),
                label: 'Take everything off',
                onPress: () {
                  me.setBanner(null);
                  wear(Cosmetics.none);
                },
              ),
          ],
        );
      },
    );
  }
}

bool _pushPicker(BuildContext context, CosmeticKind kind) {
  push(context, (_) => CosmeticPickerScreen(kind: kind));
  return true;
}

/// Opens [LookAside] in the aside at the window's end beside the page at [context], at [kind]'s pieces where given.
/// False, and nothing opened, where there is no aside to open it in (a phone, a page with no shell round it): each
/// kind's own page is for there.
bool openLookAside(BuildContext context, {CosmeticKind? kind}) {
  final shell = AppShell.maybeOf(context);
  if (shell == null || threadPlaceOf(context) != ThreadPlace.aside) return false;
  return shell.openAside(ShellAside(id: LookAside.id, builder: (context, close) => LookAside(onClose: close, at: kind)));
}

LucideIcon _iconOf(CosmeticKind kind) => switch (kind) {
      CosmeticKind.decoration => Lucide.sparkles,
      CosmeticKind.border => Lucide.circleUser,
      CosmeticKind.banner => Lucide.image,
      CosmeticKind.name => Lucide.type,
      CosmeticKind.effect => Lucide.flame,
      CosmeticKind.frame => Lucide.squareDashed,
      CosmeticKind.nameplate => Lucide.tag,
    };

/// Puts [c] on: kept, told to friends and said again in every space.
void wear(Cosmetics c) {
  Me.instance.setCosmetics(c);
  Buddies.instance.shareProfile();
  Voice.instance.sayMeEverywhere();
}

/// Wears the ready-made banner [id] ('' for none) in place of a picture of your own, which is taken away.
void wearBanner(String id) {
  Me.instance.setBanner(null);
  wear(Me.instance.cosmetics.withKind(CosmeticKind.banner, id));
}

/// A banner of your own (GMFB-34: the banner was one of ten ready-made ones only): asks for a picture and which band
/// of it (pickBannerPicture), keeps it and tells friends.
/// The ready-made banner chosen stays as it is: what a build from before draws, and what a space is told. False where
/// none was chosen or it couldn't be used (said in a toast).
Future<bool> chooseBannerPicture(BuildContext context) async {
  final made = await pickBannerPicture(context);
  if (made == null) return false;
  Me.instance.setBanner(made);
  Buddies.instance.shareProfile();
  if (context.mounted) toast(context, 'Your banner is set. Your friends will see it.');
  return true;
}

/// How the profile looks with [cosmetics]: the banner, the dressed face over its edge, the name in its effect, and the
/// profile effect over all of it, as the card draws them.
class _Preview extends StatelessWidget {
  const _Preview({required this.cosmetics, required this.name, required this.picture, this.banner = ''});
  final Cosmetics cosmetics;
  final String name;
  final String picture;
  final String banner;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final face = t.lenOf('4rem');
    final bannerH = t.lenOf('4.5rem');
    final hues = [t.color('app-paper-3'), t.color('app-paper-2')];
    return ClipRRect(
      key: const ValueKey('look-preview'),
      borderRadius: BorderRadius.circular(t.radius('lg')),
      child: Stack(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: bannerH + face / 2,
            child: Stack(clipBehavior: Clip.none, children: [
              PositionedDirectional(
                start: 0,
                end: 0,
                top: 0,
                height: bannerH,
                child: CosmeticBanner(id: cosmetics.banner, picture: banner, fallback: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: hues)))),
              ),
              PositionedDirectional(
                start: t.space(4),
                top: bannerH - face / 2,
                child: DressedFace(size: face, cosmetics: cosmetics, face: ProfileFace(name: name, picture: picture, size: face)),
              ),
            ]),
          ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(3)),
            child: NameEffectText(name.isEmpty ? 'You' : name, id: cosmetics.name, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink'))),
          ),
        ]),
        if (cosmetics.effect.isNotEmpty) Positioned.fill(child: ProfileEffectLayer(id: cosmetics.effect)),
      ]),
    );
  }
}

/// The pieces of one kind, as tiles: None first, then each piece drawn as it would be worn. The one worn is ringed.
class CosmeticPickerScreen extends StatelessWidget implements UsagePage {
  const CosmeticPickerScreen({super.key, required this.kind});
  final CosmeticKind kind;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'cosmetics';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = Me.instance;
    return GhostPage(
      title: kind.label,
      body: ListenableBuilder(
        listenable: me,
        builder: (context, _) {
          // Every piece anyone may wear and those of the packs this person has been given, the packs' first; then the
          // pieces of packs they haven't, locked.
          final pieces = CosmeticCatalog.listed(kind, me.held);
          final wide = kind == CosmeticKind.banner || kind == CosmeticKind.name || kind == CosmeticKind.nameplate;
          // A banner can be a picture of your own (GMFB-34), its tile after None; not in a browser, which can't choose
          // a picture yet. While one is worn no ready-made banner is ringed: pressing one takes its place.
          final own = kind == CosmeticKind.banner && !Sms.browser ? 1 : 0;
          final mine = kind == CosmeticKind.banner ? me.banner : '';
          final worn = mine.isNotEmpty ? null : me.cosmetics.of(kind);
          return GridView.builder(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(3), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: wide ? t.lenOf('14rem') : t.lenOf('8rem'),
              mainAxisSpacing: t.space(3),
              crossAxisSpacing: t.space(3),
              childAspectRatio: wide ? 2.4 : 0.85,
            ),
            itemCount: pieces.length + 1 + own,
            itemBuilder: (context, i) {
              if (own == 1 && i == 1) {
                return _Tile(
                  key: const ValueKey('piece-own'),
                  kind: kind,
                  piece: null,
                  label: mine.isEmpty ? 'Your picture' : 'Change your picture',
                  show: mine.isEmpty ? Center(child: AppIcon(Lucide.image, size: 22, color: context.tokens.color('app-ink-3'))) : ClipRRect(borderRadius: BorderRadius.circular(context.tokens.radius('md')), child: CosmeticBanner(id: '', picture: mine, fallback: const SizedBox.shrink())),
                  worn: mine.isNotEmpty,
                  onPick: () => chooseBannerPicture(context),
                );
              }
              final piece = i == 0 ? null : pieces[i - 1 - own];
              final id = piece?.id ?? '';
              // Not theirs yet: a pack they haven't been given, or a piece in the shop they haven't bought (a press opens
              // the shop).
              final locked = piece != null && !piece.openTo(me.held);
              final inShop = locked && piece.price != null && (piece.pack == null || piece.pack!.heldBy(me.held));
              return _Tile(
                key: ValueKey('piece-${id.isEmpty ? 'none' : id}'),
                kind: kind,
                piece: piece,
                worn: worn == id,
                locked: !locked ? null : (inShop ? 'In the shop'.t : piece.pack!.short),
                onPick: !locked
                    ? () => kind == CosmeticKind.banner ? wearBanner(id) : wear(me.cosmetics.withKind(kind, id))
                    : inShop
                        ? () => push<void>(context, (_) => const ShopPage())
                        : () => toast(context, 'Part of the {pack}. It isn\'t yours yet.'.tf({'pack': piece.pack!.label})),
              );
            },
          );
        },
      ),
    );
  }
}

/// Your look, changed beside your profile (Matt, 2026-12-02: "update the profile page editing to include an aside to
/// change things like the frames and nameplates and other profile decorations without having to go to the store"): in
/// the aside at the window's end, where a thread opens, every kind a profile wears with the pieces that are yours,
/// None first, each worn with one press while the profile beside it shows the change. Pieces not yours yet stay in
/// the shop, a row at the end going there where there are any.
class LookAside extends StatefulWidget {
  const LookAside({super.key, required this.onClose, this.at});
  final VoidCallback onClose;

  /// The kind to show first, scrolled to; the top where null.
  final CosmeticKind? at;

  /// The aside's [ShellAside.id].
  static const id = 'look';

  /// The kinds in the order shown: what sits by the name first, as the profile editor's of other apps have them.
  static const order = [CosmeticKind.nameplate, CosmeticKind.decoration, CosmeticKind.name, CosmeticKind.banner, CosmeticKind.effect, CosmeticKind.frame];

  @override
  State<LookAside> createState() => _LookAsideState();
}

class _LookAsideState extends State<LookAside> {
  final _keys = {for (final k in CosmeticKind.values) k: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _scroll();
  }

  @override
  void didUpdateWidget(LookAside old) {
    super.didUpdateWidget(old);
    if (old.at != widget.at) _scroll();
  }

  void _scroll() {
    final at = widget.at;
    if (at == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _keys[at]?.currentContext;
      if (c != null && c.mounted) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = Me.instance;
    return Semantics(
      container: true,
      label: 'Your look',
      child: ColoredBox(
        key: const ValueKey('look-aside'),
        color: t.color('glacier-bg'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), MediaQuery.paddingOf(context).top + t.space(2), t.space(1), t.space(2)),
            child: Row(children: [
              AppIcon(Lucide.sparkles, size: 16, color: t.color('app-ink-3')),
              SizedBox(width: t.space(2)),
              Expanded(child: Text('Your look', style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink')))),
              IconTap(key: const ValueKey('look-aside-close'), icon: Lucide.x, label: 'Close', onPressed: widget.onClose),
            ]),
          ),
          Container(height: t.len('glacier-hairline'), color: t.color('app-rule')),
          Expanded(
            child: ListenableBuilder(
              listenable: me,
              builder: (context, _) {
                var more = false;
                final sections = <Widget>[];
                for (final kind in LookAside.order) {
                  if (!CosmeticKind.worn.contains(kind)) continue;
                  final listed = CosmeticCatalog.listed(kind, me.held);
                  final pieces = [for (final p in listed) if (p.openTo(me.held)) p];
                  if (pieces.length < listed.length) more = true;
                  final own = kind == CosmeticKind.banner && !Sms.browser;
                  final mine = kind == CosmeticKind.banner ? me.banner : '';
                  final worn = mine.isNotEmpty ? null : me.cosmetics.of(kind);
                  final wide = kind == CosmeticKind.banner || kind == CosmeticKind.name || kind == CosmeticKind.nameplate;
                  final tiles = <Widget>[
                    _Tile(key: ValueKey('look-${kind.name}-none'), kind: kind, piece: null, worn: worn == '', onPick: () => kind == CosmeticKind.banner ? wearBanner('') : wear(me.cosmetics.withKind(kind, ''))),
                    if (own)
                      _Tile(
                        key: ValueKey('look-${kind.name}-own'),
                        kind: kind,
                        piece: null,
                        label: mine.isEmpty ? 'Your picture' : 'Change your picture',
                        show: mine.isEmpty ? Center(child: AppIcon(Lucide.image, size: 22, color: t.color('app-ink-3'))) : ClipRRect(borderRadius: BorderRadius.circular(t.radius('md')), child: CosmeticBanner(id: '', picture: mine, fallback: const SizedBox.shrink())),
                        worn: mine.isNotEmpty,
                        onPick: () => chooseBannerPicture(context),
                      ),
                    for (final p in pieces)
                      _Tile(key: ValueKey('look-${kind.name}-${p.id}'), kind: kind, piece: p, worn: worn == p.id, onPick: () => kind == CosmeticKind.banner ? wearBanner(p.id) : wear(me.cosmetics.withKind(kind, p.id))),
                  ];
                  sections.add(Padding(
                    key: _keys[kind],
                    padding: EdgeInsets.only(bottom: t.space(5)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: EdgeInsets.only(bottom: t.space(2)),
                        child: Text(kind.label, style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
                      ),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: wide ? 2 : 3,
                        mainAxisSpacing: t.space(2),
                        crossAxisSpacing: t.space(2),
                        childAspectRatio: wide ? 2.0 : 0.85,
                        children: tiles,
                      ),
                    ]),
                  ));
                }
                // Every section built, not only those in view: a kind's row on the page scrolls to its section.
                return SingleChildScrollView(
                  padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(3), t.space(4), t.space(6) + MediaQuery.paddingOf(context).bottom),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ...sections,
                    if (more)
                      SettingRow(
                        key: const ValueKey('look-aside-shop'),
                        icon: AppIcon(Lucide.store, size: 18),
                        label: 'More in the shop',
                        onPress: () => push<void>(context, (_) => const ShopPage()),
                      ),
                  ]),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

/// One tile: the piece as it would look worn alone on your own face, name or card (None: a ban sign), its name under.
class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.kind, required this.piece, required this.worn, required this.onPick, this.label, this.show, this.locked});
  final CosmeticKind kind;
  final Cosmetic? piece;

  /// Not theirs yet: drawn faded, with a lock and this under its name (the pack's, or "In the shop").
  final String? locked;

  /// For a tile that is not a piece (a banner picture of your own): what it is called and what it shows.
  final String? label;
  final Widget? show;
  final bool worn;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = Me.instance;
    final p = piece;
    final face = t.lenOf('3rem');
    Widget show;
    if (this.show != null) {
      show = this.show!;
    } else if (p == null) {
      show = Center(child: AppIcon(Lucide.ban, size: 22, color: t.color('app-ink-3')));
    } else {
      final just = Cosmetics.none.withKind(kind, p.id);
      show = switch (kind) {
        CosmeticKind.decoration || CosmeticKind.border => Center(child: DressedFace(size: face, cosmetics: just, face: ProfileFace(name: me.shownName, picture: me.pictureSharp, size: face))),
        CosmeticKind.banner => ClipRRect(borderRadius: BorderRadius.circular(t.radius('md')), child: CosmeticBanner(id: p.id, fallback: const SizedBox.shrink())),
        CosmeticKind.name => Center(child: NameEffectText(me.shownName.isEmpty ? p.label : me.shownName, id: p.id, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink')))),
        // A small card in the frame, the whole of it shown in the tile.
        CosmeticKind.frame => Center(child: FittedBox(child: _FramedCard(id: p.id))),
        CosmeticKind.effect => ClipRRect(
            borderRadius: BorderRadius.circular(t.radius('md')),
            child: Stack(children: [Positioned.fill(child: ColoredBox(color: t.color('app-paper-3'))), Positioned.fill(child: ProfileEffectLayer(id: p.id))]),
          ),
        // Your own name on the plate, the whole plate shown in the tile.
        CosmeticKind.nameplate => Center(child: FittedBox(fit: BoxFit.scaleDown, child: NameTag(me.shownName.isEmpty ? p.label : me.shownName, id: p.id, style: pageText(t, t.fontSize('md'), weight: 'bold')))),
      };
    }
    final lock = locked;
    if (lock != null) {
      show = Stack(children: [
        Positioned.fill(child: Opacity(opacity: 0.4, child: show)),
        PositionedDirectional(top: 0, end: 0, child: AppIcon(Lucide.lock, size: 14, color: t.color('app-ink-2'))),
      ]);
    }
    return GlacierPressable(
      onPressed: onPick,
      semanticLabel: '${label ?? p?.label ?? 'None'}${worn ? ', worn' : ''}${lock != null ? ', $lock' : ''}',
      builder: (context, state) => Container(
        padding: EdgeInsets.all(t.space(2)),
        decoration: BoxDecoration(
          color: t.color(state.pressed ? 'app-paper-3' : 'app-paper-2'),
          borderRadius: BorderRadius.circular(t.radius('lg')),
          border: Border.all(color: worn ? t.color('app-ink') : t.color('app-rule'), width: worn ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: show),
          SizedBox(height: t.space(1)),
          Text(label ?? p?.label ?? 'None', textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), weight: worn ? 'bold' : 'medium', color: t.color('app-ink-2'))),
          if (lock != null) Text(lock, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
        ]),
      ),
    );
  }
}

/// A plain card [CardFrame] puts frame [id] round, with room for all of it, for a tile.
class _FramedCard extends StatelessWidget {
  const _FramedCard({required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    const w = 160.0, h = 200.0;
    return Padding(
      padding: CardFrame.reach(w),
      child: CardFrame(
        id: id,
        child: Container(width: w, height: h, decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.radius('lg')))),
      ),
    );
  }
}
