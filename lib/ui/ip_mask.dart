/// Masking this device's network address from everyone, friends too (Matt, 2026-12-04: "is there a way to add a mask
/// users can turn on to mask their IP even to friends through the relay like a vpn of sorts that runs on the relays";
/// and of the Mac: "a bubble ... at the topbar that says "not masked" and users click it to turn on IP masking").
///
/// Masked ([Net.masked]), nothing of this device's goes to another person's device straight: every call, with friends
/// too, is through the relay's TURN server alone (Net.callDirectWith, lib/voice/voice.dart's relay-only connections),
/// and Direct links only through the link helpers (P2p.helpersOnly), so friends' devices see the relay's and the
/// helpers' addresses, never this one's. Link previews are always fetched by the relay (lib/plugins/embeds.dart).
/// The relay itself still sees the address, as any server a device talks to does: going through another relay or Tor
/// (hide_from_relay.dart) is what hides it from that too.
///
/// It is the same choice as Settings › Routes › Direct's "Only through link helpers", named for what it does.
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/net.dart' show Net;
import '../net/tunnel/tunnel.dart' show Tunnel, TunnelWay;
import 'hide_from_relay.dart' show chooseTunnel, tunnelStatusWords, tunnelWayWords;
import 'common.dart';
import 'nav_bar.dart' show HoverTip;

/// What the switch and the bubble say.
const ipMaskLabel = 'Mask my IP address';
String ipMaskHint() => 'Calls and direct links with friends go through the relay too, so nobody you talk to learns your device\'s network address. Calls may take a moment longer to connect.'.t;
String ipMaskFooter() => 'Anyone who isn\'t your friend never learns it either way, and link previews are always fetched by the relay. The relay itself still sees your address, as any server does: a VPN hides it from that too.'.t;

/// Turns masking on or off, and says so where there is somewhere to say it.
Future<void> setIpMask(BuildContext? context, bool on) async {
  await Net.instance.setMasked(on);
  if (context != null && context.mounted) {
    try {
      toast(context, on ? 'Your IP address is masked'.t : 'Your IP address is no longer masked'.t);
    } catch (_) {}
  }
}

/// The bubble on the Mac's title strip (lib/desktop/ui/desk_title_bar.dart): "Not masked", pressed to mask; "Masked",
/// pressed to see what that means and turn it off. [context] for its sheet is the one under the strip.
///
/// Hidden from the relay too (Settings' "Hide it from your relay too", lib/net/tunnel/tunnel.dart), it says so: masked
/// once the way chosen is through, "Connecting…" while Tor finds its way in, "Not connected" where it can't (nothing
/// goes any other way meanwhile), pressed for what is wrong and to stop.
class IpMaskChip extends StatelessWidget {
  const IpMaskChip({super.key, this.side = 28, required this.under});
  final double side;
  final BuildContext? Function() under;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([Net.instance, Tunnel.instance]),
      builder: (context, _) {
        final tunnel = Tunnel.instance;
        final through = tunnel.on;
        final stuck = through && (!tunnel.ready || tunnel.trouble != null);
        final masked = Net.instance.masked || (through && !stuck);
        final word = stuck ? (tunnel.trouble != null ? 'Not connected'.t : 'Connecting…'.t) : masked ? 'Masked'.t : 'Not masked'.t;
        final tip = through ? (tunnelStatusWords(tunnel) ?? tunnelWayWords(tunnel.way)) : masked ? 'Your IP address is masked'.t : 'Mask my IP address'.t;
        final hue = stuck ? t.warn : masked ? t.online : t.warn;
        return HoverTip(
          message: tip,
          below: true,
          end: true,
          child: GlacierPressable(
            key: const ValueKey('ip-mask-chip'),
            semanticLabel: '$word. $tip',
            onPressed: () {
              final c = under() ?? context;
              if (!masked && !through) {
                setIpMask(c, true);
                return;
              }
              showChoices(
                c,
                title: through ? tip : 'Your IP address is masked'.t,
                header: Padding(
                  padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
                  child: Text(through ? tunnelChipHint(tunnel.way) : ipMaskHint(), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
                ),
                choices: [
                  if (through) Choice('Stop hiding it from your relay'.t, Lucide.globe, () => chooseTunnel(c, TunnelWay.off)),
                  if (Net.instance.masked && !through) Choice('Turn off masking'.t, Lucide.eye, () => setIpMask(c, false)),
                ],
              );
            },
            builder: (context, state) => GlacierFocusRing(
              visible: state.focused,
              radius: t.radius('full'),
              child: Container(
                height: side,
                padding: EdgeInsets.symmetric(horizontal: t.space(3)),
                decoration: BoxDecoration(
                  color: t.color(state.pressed ? 'app-paper-3' : 'app-paper-2'),
                  borderRadius: BorderRadius.circular(side / 2),
                  border: Border.all(color: masked ? t.color('app-rule') : hue.withValues(alpha: 0.6)),
                ),
                alignment: Alignment.center,
                child: ExcludeSemantics(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    AppIcon(stuck ? Lucide.eyeOff : masked ? Lucide.shieldCheck : Lucide.eye, size: 15, color: hue),
                    SizedBox(width: t.space(1)),
                    Text(word, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color(masked ? 'app-ink-2' : 'app-ink'))),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// What the bubble's sheet says of the way out chosen.
String tunnelChipHint(TunnelWay way) => way == TunnelWay.tor
    ? 'Everything Uplink connects to goes through the Tor network, so neither your relay nor anyone you talk to learns your network address. Calls still go through your relay\'s call server.'.t
    : 'Your connection to your relay goes through another relay first, so your relay sees only that one\'s address, and nobody you talk to learns yours. Calls still go through your relay\'s call server.'.t;
