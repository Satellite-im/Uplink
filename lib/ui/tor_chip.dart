/// The Tor bubble on the Mac's title strip, beside the IP bubble (Matt, 2026-12-05: "also add the Tor bubble to the
/// titlebar on mac through an icon find a tor icon that fits our pack"): Tor's onion alone (Lucide.onion, drawn in
/// Phosphor's manner by tool/phosphor-own/onion.py, as Phosphor has none), faint while Uplink doesn't go through Tor,
/// in the colour of being online once it does, and in the warning colour while it finds its way in or can't. Pressed
/// while off it goes through Tor; while on, a sheet says how it stands and stops it. Not drawn where this build of
/// Uplink has no Tor.
///
/// It is drawn as the IP bubble beside it is (Matt, 2026-12-05: "Make the tor button match the mask ip button it's a
/// bit different right now"): the same plain fill, pressed or not, the same 15-point icon, and the same quiet ring
/// once through, where it was tinted and ringed green; the warning ring only while Tor finds its way in or can't, as
/// the IP bubble's "Connecting…" and "Not connected" have.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/tunnel/tor_state.dart';
import '../net/tunnel/tunnel.dart';
import 'common.dart';
import 'hide_from_relay.dart' show chooseTunnel, hideFromRelayOffered, tunnelSays, tunnelStatusWords;
import 'ip_mask.dart' show tunnelChipHint;
import 'nav_bar.dart' show HoverTip;

/// How Tor stands for the bubble: off (or going through another relay), finding its way in, through, or stuck.
enum TorChipState { off, coming, through, stuck }

/// [tunnel]'s Tor as the bubble and the relay pill's popunder (lib/ui/relay_pill.dart PrivacyRows) draw it.
TorChipState torChipState(Tunnel tunnel) {
  if (tunnel.way != TunnelWay.tor) return TorChipState.off;
  if (tunnel.trouble != null || tunnel.torState == TorState.failed) return TorChipState.stuck;
  return tunnel.ready ? TorChipState.through : TorChipState.coming;
}

class TorChip extends StatelessWidget {
  const TorChip({super.key, this.side = 28, required this.under, this.tunnel});
  final double side;

  /// The context under the strip, for the sheet and the toasts: the strip stands above the app's navigator.
  final BuildContext? Function() under;

  /// The app's own unless a test gives one.
  final Tunnel? tunnel;

  /// Whether there is a bubble at all: Tor is in this build of Uplink, and this isn't a browser.
  static bool offered([Tunnel? tunnel]) => hideFromRelayOffered() && (tunnel ?? Tunnel.instance).torOffered;

  Future<void> _start(BuildContext context, Tunnel tu) async {
    final problem = await chooseTunnel(context, TunnelWay.tor, tunnel: tu);
    if (problem != null && context.mounted) toast(context, tunnelSays(problem), tone: GlacierToastTone.danger);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final tu = tunnel ?? Tunnel.instance;
    return ListenableBuilder(
      listenable: tu,
      builder: (context, _) {
        if (!offered(tu)) return const SizedBox.shrink();
        final state = torChipState(tu);
        final on = state != TorChipState.off;
        // Ringed in the warning colour only while it needs looking at, as the IP bubble is: through, the onion's
        // colour says so on the same plain fill and ring as "Masked".
        final warns = state == TorChipState.coming || state == TorChipState.stuck;
        final hue = switch (state) {
          TorChipState.through => t.online,
          TorChipState.coming || TorChipState.stuck => t.warn,
          TorChipState.off => t.color('app-ink-3'),
        };
        final tip = on ? (tunnelStatusWords(tu) ?? 'Through Tor'.t) : 'Route through Tor'.t;
        return HoverTip(
          message: tip,
          below: true,
          end: true,
          child: GlacierPressable(
            key: const ValueKey('tor-chip'),
            semanticLabel: tip,
            onPressed: () {
              final c = under() ?? context;
              if (!on) return unawaited(_start(c, tu));
              showChoices(
                c,
                title: tip,
                header: Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
                  child: Text(tunnelChipHint(TunnelWay.tor), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
                ),
                choices: [Choice('Stop hiding it from your relay'.t, Lucide.globe, () => chooseTunnel(c, TunnelWay.off, tunnel: tu))],
              );
            },
            builder: (context, press) => GlacierFocusRing(
              visible: press.focused,
              radius: t.radius('full'),
              child: Container(
                key: ValueKey('tor-chip-${state.name}'),
                width: side,
                height: side,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.color(press.pressed ? 'app-paper-3' : 'app-paper-2'),
                  border: Border.all(color: warns ? hue.withValues(alpha: 0.6) : t.color('app-rule')),
                ),
                alignment: Alignment.center,
                child: ExcludeSemantics(child: AppIcon(Lucide.onion, size: 15, color: hue)),
              ),
            ),
          ),
        );
      },
    );
  }
}
