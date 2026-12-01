/// The shop (Matt, 2026-11-30: "work on a shop area in the app that can be accessed from the profile page via a CTA
/// button, include the upcoming name effects we're working on ... for sale via stardust names should be about 500
/// stardust"): every piece of the catalog with a price (lib/me/cosmetics.dart, Cosmetic.price), shown as it would look
/// on you, bought with Stardust (Me.buy: the relay takes its own price and keeps what you own), then put on from here
/// or from Profile › Look. Name effects first, then the decorations round your picture and the effects over your card
/// (Matt, 2026-12-01, the shader ones: lib/ui/shader_cosmetics.dart).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../me/cosmetics.dart';
import '../me/me.dart';
import 'common.dart';
import 'cosmetics_picker.dart' show wear;
import 'cosmetics_ui.dart';
import 'profile_card.dart' show ProfileFace;
import 'shader_cosmetics.dart' show ShaderCosmetic;
import 'souls.dart' show SoulFlame, soulsCount;

/// The call to the shop on the profile page: your Stardust, and a press into the shop.
class ShopCta extends StatelessWidget {
  const ShopCta({super.key, this.onOpen});

  /// What a press does, where the shop must open some other way (from a sheet that closes first); into the shop over
  /// this page otherwise.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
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

/// The shop itself.
class ShopPage extends StatelessWidget {
  const ShopPage({super.key});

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
          List<Cosmetic> sold(CosmeticKind kind) => [for (final c in CosmeticCatalog.forSale) if (c.kind == kind && (c.pack == null || c.pack!.heldBy(me.held))) c];
          final names = sold(CosmeticKind.name), decorations = sold(CosmeticKind.decoration), effects = sold(CosmeticKind.effect);
          return ListView(
            key: const ValueKey('shop-page'),
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(3), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
            children: [
              // Your Stardust.
              Container(
                key: const ValueKey('shop-stardust'),
                padding: EdgeInsets.all(t.space(4)),
                decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('xl'))),
                child: Row(children: [
                  const SoulFlame(size: 30),
                  SizedBox(width: t.space(3)),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text('${soulsCount(me.souls)} ${'Stardust'.t}', style: pageText(t, t.fontSize('xl'), weight: 'bold', color: t.color('app-ink'))),
                      Tr('Earned from bug bounties and given by friends. Spend it here.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4)),
                    ]),
                  ),
                ]),
              ),
              SizedBox(height: t.space(6)),
              PaneSection(
                title: 'Name effects',
                description: const Tr('Your name, moving, wherever people see it: in chats, on your profile and in members lists.'),
                children: [
                  if (names.isEmpty)
                    SettingRowBox(
                      key: const ValueKey('shop-soon'),
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: t.space(3)),
                        child: Row(children: [
                          AppIcon(Lucide.sparkles, size: 20, color: t.color('app-ink-2')),
                          SizedBox(width: t.space(3)),
                          Expanded(child: Tr('New name effects are on their way. Check back soon.', style: pageText(t, t.fontSize('md'), color: t.color('app-ink-2')))),
                        ]),
                      ),
                    ),
                  for (final c in names) _ShopItem(piece: c),
                ],
              ),
              if (decorations.isNotEmpty) ...[
                SizedBox(height: t.space(6)),
                PaneSection(
                  key: const ValueKey('shop-decorations'),
                  title: 'Profile picture borders',
                  description: const Tr('Round your picture on your profile card. Each plays for a while, settles, and comes back.'),
                  children: [for (final c in decorations) _ShopItem(piece: c)],
                ),
              ],
              if (effects.isNotEmpty) ...[
                SizedBox(height: t.space(6)),
                PaneSection(
                  key: const ValueKey('shop-effects'),
                  title: 'Profile effects',
                  description: const Tr('Over your whole profile card. Each plays for a while, settles, and comes back.'),
                  children: [for (final c in effects) _ShopItem(piece: c)],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// One piece for sale: how it looks on you, its price, and Buy (or Put on once it's yours, or Worn).
class _ShopItem extends StatefulWidget {
  const _ShopItem({required this.piece});
  final Cosmetic piece;

  @override
  State<_ShopItem> createState() => _ShopItemState();
}

class _ShopItemState extends State<_ShopItem> {
  bool _busy = false;

  Future<void> _buy() async {
    final c = widget.piece;
    final me = Me.instance;
    final price = c.price ?? 0;
    if (me.souls < price) {
      toast(context, 'You need {n} more Stardust for that.'.tf({'n': soulsCount(price - me.souls)}));
      return;
    }
    var sure = false;
    await showChoices(
      context,
      title: 'Buy {name} for {price} Stardust?'.tf({'name': c.label, 'price': soulsCount(price)}),
      choices: [
        Choice('Buy'.t, Lucide.sparkles, () => sure = true),
        Choice('Not now'.t, Lucide.x, () {}),
      ],
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    try {
      await me.buy(c.shopId);
      if (mounted) toast(context, 'It\'s yours: put it on here or in Profile › Look.'.t);
    } on MeError catch (e) {
      if (mounted) toast(context, e.message, tone: GlacierToastTone.danger);
    } catch (_) {
      if (mounted) toast(context, 'The shop couldn\'t sell that just now.'.t, tone: GlacierToastTone.danger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final me = Me.instance;
    final c = widget.piece;
    final mine = c.openTo(me.held);
    final worn = me.cosmetics.of(c.kind) == c.id;
    final name = me.shownName.isEmpty ? c.label : me.shownName;
    final (label, action) = worn
        ? ('Worn'.t, null)
        : mine
            ? ('Put on'.t, () => wear(me.cosmetics.withKind(c.kind, c.id)))
            : ('Buy'.t, _busy ? null : _buy);
    // Keys by kind past name effects, whose ids another kind may share (a Nebula name and a Nebula effect).
    final key = c.kind == CosmeticKind.name ? c.id : '${c.kind.wire}-${c.id}';
    // As it would look on you: a picture dressed in it, or a small card with it playing over it.
    final face = t.lenOf('3rem');
    final Widget? look = switch (c.kind) {
      CosmeticKind.decoration => SizedBox.square(
          dimension: face + 2 * ShaderCosmetic.reachOf(face),
          child: Center(child: DressedFace(size: face, cosmetics: Cosmetics.none.withKind(c.kind, c.id), face: ProfileFace(name: me.shownName, picture: me.pictureSharp, size: face))),
        ),
      CosmeticKind.effect => ClipRRect(
          borderRadius: BorderRadius.circular(t.radius('md')),
          child: SizedBox(
            width: t.lenOf('4.5rem'),
            height: t.lenOf('6rem'),
            child: Stack(children: [Positioned.fill(child: ColoredBox(color: t.color('app-paper-3'))), Positioned.fill(child: ProfileEffectLayer(id: c.id))]),
          ),
        ),
      _ => null,
    };
    return SettingRowBox(
      key: ValueKey('shop-item-$key'),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.space(2)),
        child: Row(children: [
          if (look != null) ...[look, SizedBox(width: t.space(3))],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (look == null) ...[
                NameEffectText(name, id: c.id, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink'))),
                SizedBox(height: t.space(1)),
              ],
              Row(children: [
                Flexible(child: Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: look == null ? pageText(t, t.fontSize('sm'), color: t.color('app-ink-2')) : pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink')))),
                if (!mine && c.price != null) ...[
                  SizedBox(width: t.space(2)),
                  const SoulFlame(size: 13),
                  SizedBox(width: 3),
                  Text(soulsCount(c.price!), key: ValueKey('shop-price-$key'), style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
                ],
              ]),
            ]),
          ),
          SizedBox(width: t.space(3)),
          GlacierPressable(
            key: ValueKey('shop-action-$key'),
            onPressed: action,
            semanticLabel: '$label ${c.label}',
            builder: (context, state) => Container(
              padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
              decoration: BoxDecoration(
                color: action == null ? t.color('app-paper-3') : t.color(state.pressed ? 'app-ink-2' : 'app-ink'),
                borderRadius: BorderRadius.circular(t.radius('full')),
              ),
              child: Text(label, style: pageText(t, t.fontSize('sm'), weight: 'bold', color: action == null ? t.color('app-ink-3') : t.color('app-paper'))),
            ),
          ),
        ]),
      ),
    );
  }
}
