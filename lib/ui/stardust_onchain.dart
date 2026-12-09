/// Stardust on chain, on the Stardust sheet (Stardust v2; Matt, 2026-12-09: "move when they link a wallet, show the
/// stardust as 'locked' until they do"): what the linked wallet holds, what is on its way to it, what is being spent,
/// earnings held until their 30 days are up, and what the relay keeps until a wallet is linked, with why. Where another
/// wallet is linked than this device's Uplink wallet, nothing can be spent from here: it says so, with one press to
/// link this one instead. Drawn as the locked card under it is (lib/ui/souls.dart, LockedSoulsCard).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../me/chain_stardust.dart';
import '../stardust/stardust_v2.dart';
import 'network.dart' show dayWords;
import 'souls.dart' show soulsCount, stardustGold;

class ChainStardustCard extends StatefulWidget {
  const ChainStardustCard({super.key, required this.chain, this.v2});
  final ChainStardust chain;

  /// For a test; the app's own otherwise.
  final StardustV2? v2;

  @override
  State<ChainStardustCard> createState() => _ChainStardustCardState();
}

class _ChainStardustCardState extends State<ChainStardustCard> {
  StardustV2 get _v2 => widget.v2 ?? StardustV2.instance;
  bool _busy = false;
  String? _said;

  @override
  void initState() {
    super.initState();
    _v2.addListener(_changed);
  }

  @override
  void dispose() {
    _v2.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _link() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _said = null;
    });
    try {
      await _v2.link();
    } on StardustSpendError catch (e) {
      if (mounted) setState(() => _said = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = widget.chain;
    final small = pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.4);
    final strong = pageText(t, t.fontSize('md'), weight: 'bold', color: t.color('app-ink'));
    final other = _v2.otherLinked;
    final canLink = _v2.own != null && (c.wallet == null || other);
    Widget line(Key key, LucideIcon icon, String words, {Color? color, TextStyle? style}) => Padding(
      padding: EdgeInsets.only(top: t.space(2)),
      child: Row(key: key, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: AppIcon(icon, size: 16, color: color ?? t.color('app-ink-2'))),
        SizedBox(width: t.space(2)),
        Expanded(child: Text(words, style: style ?? small)),
      ]),
    );
    final until = c.heldUntil;
    return Container(
      key: const ValueKey('souls-chain'),
      padding: EdgeInsets.all(t.space(4)),
      decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.radius('lg'))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        if (c.wallet != null)
          Row(key: const ValueKey('souls-chain-balance'), children: [
            AppIcon(LucideMore.wallet, size: 18, color: stardustGold(t)),
            SizedBox(width: t.space(2)),
            Expanded(child: Text('{n} in your wallet'.tf({'n': soulsCount(c.balance)}), style: strong)),
          ]),
        if (c.locked > 0) ...[
          if (c.wallet != null) SizedBox(height: t.space(2)),
          Row(key: const ValueKey('souls-chain-locked'), children: [
            AppIcon(Lucide.lock, size: 18, color: stardustGold(t)),
            SizedBox(width: t.space(2)),
            Expanded(child: Text('{n} stardust locked'.tf({'n': soulsCount(c.locked)}), style: strong)),
          ]),
          if (c.wallet == null)
            Padding(
              padding: EdgeInsets.only(top: t.space(1)),
              child: Tr('It moves to your wallet once one is linked. Your Uplink wallet links itself on a device that has your recovery words.', key: const ValueKey('souls-chain-why'), style: small),
            ),
        ],
        if (c.coming > 0) line(const ValueKey('souls-chain-coming'), Lucide.arrowDownToLine, '{n} on its way to your wallet'.tf({'n': soulsCount(c.coming)})),
        if (c.spending > 0) line(const ValueKey('souls-chain-spending'), Lucide.arrowUpToLine, '{n} being spent'.tf({'n': soulsCount(c.spending)})),
        if (c.heldN > 0 && until != null)
          line(const ValueKey('souls-chain-held'), Lucide.hourglass, '{n} earned, held until {date}'.tf({'n': soulsCount(c.heldN), 'date': dayWords(until.millisecondsSinceEpoch)})),
        if (other) line(const ValueKey('souls-chain-other'), Lucide.circleAlert, 'Another wallet is linked to your account, so Stardust can\'t be spent from here.'.t, color: t.danger),
        if (_said != null) line(const ValueKey('souls-chain-said'), Lucide.circleAlert, _said!, color: t.danger),
        if (canLink) ...[
          SizedBox(height: t.space(3)),
          GlacierPressable(
            key: const ValueKey('souls-chain-link'),
            onPressed: _busy || _v2.linking ? null : () => unawaited(_link()),
            semanticLabel: other ? 'Link this wallet instead'.t : 'Link your Uplink wallet'.t,
            builder: (context, state) => Row(mainAxisSize: MainAxisSize.min, children: [
              AppIcon(Lucide.link, size: 14, color: t.color(state.pressed ? 'app-ink-2' : 'app-ink')),
              SizedBox(width: t.space(1)),
              Text(
                _busy || _v2.linking ? 'Working…'.t : (other ? 'Link this wallet instead'.t : 'Link your Uplink wallet'.t),
                style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color(state.pressed ? 'app-ink-2' : 'app-ink')),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}
