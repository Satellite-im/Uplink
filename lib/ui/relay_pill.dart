/// The relay pill on the Mac's title strip (a shield alone since 2026-12-07, below, which grows to say the relay while
/// its popunder is open) (Matt, 2026-12-05: "add a status pill to the titlebar that we can hover to
/// see all the offical relay status with pings and pick which relay we want to use"): a dot in the colour of how the
/// relay in use stands, its city and how far it is. Pressed, a popunder (Matt, 2026-12-06: "open a popunder that shows
/// the relay map and the option to turn it off or switch to different relays") draws every official relay on the map
/// (lib/ui/relay_web.dart) with its ping and links, the one in use ringed; pressing another moves this account to it,
/// as Settings › Routes › Relay server does (Net.useRelay, asked first with what moving means), and its switch takes
/// the pill off the strip.
///
/// It is the strip's one place for privacy too (Matt, 2026-12-07: "move ip masking, onion router and the relay into one
/// popunder that has a shield icon"): the pill leads with a shield, checked in the online colour while this device's
/// address is masked or it goes through Tor, and the popunder opens with Mask my IP address and Route through Tor,
/// each a switch, over the relays. The IP and Tor bubbles that stood beside it (lib/ui/ip_mask.dart IpMaskChip,
/// lib/ui/tor_chip.dart TorChip) are off the strip.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/added_relays.dart';
import '../net/circle_fallback.dart';
import '../net/net.dart';
import '../net/official_relays.dart';
import '../net/relay_choice.dart' show relayInUseWords, tidyRelayAddress;
import '../net/tunnel/tunnel.dart' show Tunnel, TunnelWay;
import 'common.dart';
import 'nav_bar.dart' show HoverTip;
import 'hide_from_relay.dart' show chooseTunnel, hideFromRelayOffered, tunnelSays, tunnelStatusWords;
import 'ip_mask.dart' show ipMaskLabel, setIpMask;
import 'tor_chip.dart' show TorChip, TorChipState, torChipState;
import 'added_relays_section.dart' show useAddedRelay;
import 'circle_fallback_ui.dart';
import 'relay_host_section.dart' show decideRelay;
import 'relay_web.dart';
import 'settings.dart' show SettingsSectionScreen;
import 'shell.dart' show AppShell, AppShellState;

/// How a ping reads: "42 ms", or a dash where the relay didn't answer.
String pingWords(RelayStatus? s) => s == null ? '…' : (!s.up ? 'Down'.t : (s.ms == null ? '' : '{ms} ms'.tf({'ms': s.ms})));

/// An added relay's answer as an official one's (lib/net/added_relays.dart), for [pingWords] and [relayHue].
RelayStatus? addedStatus(AddedRelayStatus? a) => a == null ? null : RelayStatus(up: a.up, ms: a.ms, at: a.at);

/// The colour of how a relay stands: online answering quickly, warning slow or not asked yet, danger down.
Color relayHue(Tokens t, RelayStatus? s) {
  if (s == null) return t.color('app-ink-3');
  if (!s.up) return t.danger;
  return (s.ms ?? 0) > 400 ? t.warn : t.online;
}

/// One of Uplink's official relays by its city, in the language drawn now ([relayInUseWords]' own, which lib/net keeps
/// in English).
String officialRelayWords(OfficialRelay r) => r.home ? relayInUseWords(Net.defaultHub) : 'Uplink\'s relay in {city}'.tf({'city': r.city});

/// Moves to [relay] where the person says yes, and says how that went.
Future<void> pickRelay(BuildContext context, OfficialRelay relay, {Net? net}) async {
  final n = net ?? Net.instance;
  if (relay.isAt(n.hubUrl)) return;
  final r = await n.useRelay(relay.home ? '' : relay.hub, decide: (url, check) => decideRelay(context, url, check));
  if (!context.mounted || r.declined) return;
  toast(context, r.problem ?? 'Using {relay}'.tf({'relay': officialRelayWords(relay)}), tone: r.problem == null ? GlacierToastTone.neutral : GlacierToastTone.danger);
}

/// Opens Settings › Routes › Relay server (Matt, 2026-12-06: "a button to open relay settings" in the pill's popunder):
/// in the app's frame where there is one, over [context]'s pages where not.
void openRelaySettings(BuildContext context) {
  final shell = AppShell.maybeOf(context) ?? AppShellState.live;
  if (shell != null && shell.mounted) return shell.settings('routes-relay');
  if (context.mounted) push<void>(context, (_) => const SettingsSectionScreen('routes-relay'));
}

/// Where it is kept whether the pill is on the title strip (on unless the popunder's switch turned it off; Settings ›
/// Routes › Relay server turns it on again).
const relayPillKey = 'title_relay_pill';

/// Whether the pill is shown on the title strip.
bool relayPillShown(AppState? app) => app?.flag(relayPillKey) ?? true;

class RelayPill extends StatefulWidget {
  const RelayPill({super.key, this.side = 28, required this.under, this.relays, this.added, this.net, this.app, this.fallback, this.tunnel});
  final double side;

  /// The context under the strip, for the sheet and the toasts: the strip stands above the app's navigator.
  final BuildContext? Function() under;

  /// The app's own unless a test gives them.
  final OfficialRelays? relays;

  /// The relays added by hand (Settings › Routes › Relay server › Your relays), listed under Uplink's.
  final AddedRelays? added;
  final Net? net;

  /// Where the popunder's switch keeps the pill off; the app's own where null.
  final AppState? app;

  /// Whether the app is on a circle's relays (lib/net/circle_fallback.dart); the app's own where null.
  final CircleFallback? fallback;

  /// The way out past the relay (Tor or another relay); the app's own where null.
  final Tunnel? tunnel;

  @override
  State<RelayPill> createState() => _RelayPillState();
}

class _RelayPillState extends State<RelayPill> {
  final _portal = OverlayPortalController(debugLabel: 'relay popunder');
  final _link = LayerLink();
  // The card's own focus, asked for as it opens: on the Mac's title strip it is drawn in the window's overlay, above the
  // navigator, whose page holds the focus, so autofocus alone would leave Escape with the page. Given back as it goes.
  final _focus = FocusNode(debugLabel: 'relay popunder');
  FocusNode? _before;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  OfficialRelays get _relays => widget.relays ?? OfficialRelays.instance;
  AddedRelays get _added => widget.added ?? AddedRelays.instance;
  Net get _net => widget.net ?? Net.instance;
  CircleFallback get _fallback => widget.fallback ?? CircleFallback.instance;
  Tunnel get _tunnel => widget.tunnel ?? Tunnel.instance;

  /// Tor turned on or off from the popunder: put away first, as turning it on may ask something of its own.
  Future<void> _tor(bool on) async {
    _hide();
    final c = widget.under() ?? context;
    final problem = await chooseTunnel(c, on ? TunnelWay.tor : TunnelWay.off, tunnel: _tunnel);
    if (problem != null && c.mounted) toast(c, tunnelSays(problem), tone: GlacierToastTone.danger);
  }

  void _toggle() {
    if (_portal.isShowing) {
      _hide();
    } else if (Overlay.maybeOf(context) != null) {
      _before = FocusManager.instance.primaryFocus;
      setState(_portal.show);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _portal.isShowing) _focus.requestFocus();
      });
    }
  }

  void _hide() {
    if (!mounted || !_portal.isShowing) return;
    setState(_portal.hide);
    final before = _before;
    _before = null;
    if (_focus.hasFocus && before != null && before.context != null) before.requestFocus();
  }

  /// Off the title strip, said where it comes back.
  void _turnOff() {
    _hide();
    final app = widget.app ?? AppState.maybeOf(context) ?? Net.instance.app;
    final c = widget.under() ?? context;
    app?.set(relayPillKey, 'off');
    if (c.mounted) toast(c, 'Relay hidden from the title bar. Settings › Routes › Relay server shows it again.'.t);
  }

  /// The card as wide as the map wants (the world's own proportions, so its land isn't stretched), or the room
  /// between the pill's end and the window's far edge where a narrow window has less.
  double _cardWidth(BuildContext overlay) {
    final box = context.findRenderObject() as RenderBox?;
    final screen = MediaQuery.sizeOf(overlay).width;
    if (box == null || !box.hasSize) return 600;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final room = rtl ? screen - box.localToGlobal(Offset.zero).dx : box.localToGlobal(box.size.bottomRight(Offset.zero)).dx;
    return math.max(360, math.min(600, room - 12));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([_relays, _added, _net, _fallback, _tunnel]),
      builder: (context, _) {
        final hub = _net.hubUrl;
        // The shield: checked while this device's address is hidden (masked, or through Tor or another relay that has
        // found its way), in the warning colour while a way out is still being found or can't be.
        final through = _tunnel.on;
        final stuck = through && (!_tunnel.ready || _tunnel.trouble != null);
        final shielded = !stuck && (_net.masked || through);
        final shieldHue = stuck ? t.warn : shielded ? t.online : t.color('app-ink-3');
        final shieldWords = stuck ? (tunnelStatusWords(_tunnel) ?? 'Not masked'.t) : shielded ? (through ? (tunnelStatusWords(_tunnel) ?? 'Masked'.t) : 'Masked'.t) : 'Not masked'.t;
        final here = officialRelayAt(hub);
        // A relay added by hand is timed as the official ones are, while the pill is shown.
        final added = here == null ? _added.urls.where((u) => u == hub || u == tidyRelayAddress(hub)).firstOrNull : null;
        final status = here != null ? _relays.statusOf(here) : (added != null ? addedStatus(_added.statusOf(added)) : null);
        // On a circle's relays while none of Uplink's answers (docs/CIRCLE_RELAYS.md, section 6): said, in the colour of
        // a warning, as "On Book club's relays".
        final circle = _fallback.on;
        final hue = circle != null ? t.warn : (here == null && added == null ? t.color('app-ink-3') : relayHue(t, status));
        final name = here?.city ?? (Uri.tryParse(hub)?.host ?? hub);
        final ping = here == null && added == null ? '' : pingWords(status);
        final label = circle != null ? onCircleRelaysWords(circle) : (ping.isEmpty ? name : '$name · $ping');
        // Pressed, a popunder under it (Matt, 2026-12-06: "setup the ping indicator in the titlebar to open a popunder
        // that shows the relay map and the option to turn it off or switch to different relays"); a press anywhere
        // else, or Escape, puts it away.
        return TapRegion(
          groupId: _portal,
          onTapOutside: (_) => _hide(),
          child: OverlayPortal(
            controller: _portal,
            overlayChildBuilder: (context) => PositionedDirectional(
              start: 0,
              top: 0,
              child: CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                targetAnchor: AlignmentDirectional.bottomEnd.resolve(Directionality.of(context)),
                followerAnchor: AlignmentDirectional.topEnd.resolve(Directionality.of(context)),
                offset: Offset(0, t.space(1)),
                child: TapRegion(
                  groupId: _portal,
                  onTapOutside: (_) => _hide(),
                  child: CallbackShortcuts(
                    bindings: {const SingleActivator(LogicalKeyboardKey.escape): _hide},
                    child: Focus(
                      focusNode: _focus,
                      autofocus: true,
                      child: RelayCard(
                        width: _cardWidth(context),
                        privacy: PrivacyRows(net: _net, tunnel: _tunnel, onMask: (on) => unawaited(setIpMask(widget.under() ?? context, on)), onTor: (on) => unawaited(_tor(on))),
                        relays: _relays,
                        added: _added,
                        net: _net,
                        hubUrl: hub,
                        onCircle: circle,
                        onPick: (r) {
                          _hide();
                          final c = widget.under() ?? context;
                          unawaited(pickRelay(c, r, net: _net));
                        },
                        onPickAdded: (url) {
                          _hide();
                          final c = widget.under() ?? context;
                          unawaited(useAddedRelay(c, url, net: _net));
                        },
                        onTurnOff: _turnOff,
                        onSettings: () {
                          _hide();
                          final c = widget.under() ?? context;
                          if (c.mounted) openRelaySettings(c);
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child: CompositedTransformTarget(
              link: _link,
              // Pointed at while closed, what the shield stands for: masked or not, and the relay in use.
              child: HoverTip(
                message: '$shieldWords · $label',
                below: true,
                end: true,
                child: GlacierPressable(
                key: const ValueKey('relay-pill'),
                semanticLabel: '$shieldWords. ${'Relay: {relay}'.tf({'relay': label})}',
                onPressed: _toggle,
                builder: (context, press) {
                  // Closed, the shield alone (Matt, 2026-12-07: "remove the relay name from the topbar, it should just be a
                  // shield icon"); open, it grows to say the relay in use, its dot and ping ("when clicking it can expand
                  // the pill"). Ringed in the warning colour, closed too, while the relay is down or the app is on a
                  // circle's relays.
                  final open = _portal.isShowing;
                  final edge = (widget.side - 15) / 2;
                  return GlacierFocusRing(
                    visible: press.focused,
                    radius: t.radius('full'),
                    child: Container(
                      height: widget.side,
                      constraints: BoxConstraints(minWidth: widget.side),
                      padding: EdgeInsets.symmetric(horizontal: edge),
                      decoration: BoxDecoration(
                        color: t.color(press.pressed || open ? 'app-paper-3' : (press.hovered ? 'app-paper-3' : 'app-paper-2')),
                        borderRadius: BorderRadius.circular(widget.side / 2),
                        border: Border.all(color: circle != null || (status != null && !status.up) ? hue.withValues(alpha: 0.6) : t.color('app-rule')),
                      ),
                      alignment: Alignment.center,
                      child: ExcludeSemantics(
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          alignment: AlignmentDirectional.centerStart,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            AppIcon(shielded ? Lucide.shieldCheck : Lucide.shield, key: ValueKey('relay-pill-shield-${stuck ? 'stuck' : shielded ? 'on' : 'off'}'), size: 15, color: shieldHue),
                            if (open) ...[
                              SizedBox(width: t.space(2)),
                              Container(key: const ValueKey('relay-pill-dot'), width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: hue)),
                              SizedBox(width: t.space(2)),
                              Text(label, key: const ValueKey('relay-pill-label'), maxLines: 1, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink-2'))),
                              SizedBox(width: t.space(3) - edge > 0 ? t.space(3) - edge : 0),
                            ],
                          ]),
                        ),
                      ),
                    ),
                  );
                },
              ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The popunder under the pill: Uplink's relays on the map of the world with their pings and links (lib/ui/relay_web.dart),
/// each pressed to move to it; those added by hand under it; and a switch that takes the pill off the title strip.
class RelayCard extends StatelessWidget {
  const RelayCard({super.key, this.width = 600, required this.relays, this.added, this.net, required this.hubUrl, required this.onPick, this.onPickAdded, this.onTurnOff, this.onSettings, this.onCircle, this.privacy});
  final double width;

  /// Masking and Tor's switches, at the top ([PrivacyRows]); none where null.
  final Widget? privacy;
  final OfficialRelays relays;
  final AddedRelays? added;
  final Net? net;
  final String hubUrl;
  final void Function(OfficialRelay relay) onPick;
  final void Function(String url)? onPickAdded;

  /// Takes the pill off the title strip; no switch where null.
  final VoidCallback? onTurnOff;

  /// Opens Settings › Routes › Relay server; no row where null.
  final VoidCallback? onSettings;

  /// Where the app is while on a circle's relays: said at the top, with what doesn't work meanwhile.
  final OnCircleRelays? onCircle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final head = pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-3'));
    return ListenableBuilder(
      listenable: Listenable.merge([relays, ?added]),
      builder: (context, _) => Container(
        key: const ValueKey('relay-card'),
        width: width,
        padding: EdgeInsets.symmetric(vertical: t.space(2)),
        decoration: BoxDecoration(
          color: t.color('app-paper'),
          borderRadius: BorderRadius.circular(t.radius('lg')),
          border: Border.all(color: t.color('app-rule')),
          boxShadow: [BoxShadow(color: const Color(0x33000000), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (privacy != null) ...[
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(1), t.space(3), t.space(1)),
              child: Text('Privacy'.t, style: head),
            ),
            privacy!,
            Padding(padding: EdgeInsets.symmetric(vertical: t.space(2)), child: Container(height: 1, color: t.color('app-rule'))),
          ],
          if (onCircle != null)
            Padding(
              key: const ValueKey('relay-card-circle'),
              padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(1), t.space(3), t.space(3)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: t.warn)),
                  SizedBox(width: t.space(2)),
                  Expanded(child: Text(onCircleRelaysWords(onCircle!), style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink')))),
                ]),
                SizedBox(height: t.space(1)),
                Text(circleRelaysLimits(), style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-2'), height: 1.35)),
              ]),
            ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(1), t.space(3), t.space(2)),
            child: Text('Uplink\'s relays'.t, style: head),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.space(3)),
            child: RelayWeb(key: const ValueKey('relay-card-map'), relays: relays, net: net, onPick: onPick, trueShape: true, added: added, onPickAdded: onPickAdded),
          ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(3), t.space(1)),
            child: Text('They pass messages to each other, so friends on any of them reach you. Press one to use it.'.t, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), height: 1.35)),
          ),
          if (added != null && added!.urls.isNotEmpty) ...[
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(3), t.space(3), t.space(2)),
              child: Text('Your relays'.t, style: head),
            ),
            for (final url in added!.urls) _addedRow(context, url),
          ],
          if (onTurnOff != null || onSettings != null) Padding(padding: EdgeInsets.symmetric(vertical: t.space(2)), child: Container(height: 1, color: t.color('app-rule'))),
          if (onSettings != null)
            GlacierPressable(
              key: const ValueKey('relay-card-settings'),
              semanticLabel: 'Relay settings'.t,
              onPressed: onSettings,
              builder: (context, press) => Container(
                color: press.hovered || press.pressed ? t.color('app-paper-2') : null,
                padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
                child: ExcludeSemantics(
                  child: Row(children: [
                    AppIcon(Lucide.settings, size: 16, color: t.color('app-ink-2')),
                    SizedBox(width: t.space(2)),
                    Expanded(child: Text('Relay settings'.t, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink')))),
                    AppIcon(Lucide.chevronRight, size: 15, color: t.color('app-ink-3')),
                  ]),
                ),
              ),
            ),
          if (onTurnOff != null) ...[
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.space(3)),
              child: Row(children: [
                Expanded(child: Text('Show in the title bar'.t, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink')))),
                GlacierSwitch(key: const ValueKey('relay-card-show'), checked: true, onCheckedChange: (on) => on ? null : onTurnOff!(), ariaLabel: 'Show in the title bar'.t),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _addedRow(BuildContext context, String url) {
    final t = context.tokens;
    final s = addedStatus(added!.statusOf(url));
    final inUse = url == hubUrl || url == tidyRelayAddress(hubUrl);
    final host = AddedRelays.hostOf(url);
    return GlacierPressable(
      key: ValueKey('relay-row-added-$url'),
      semanticLabel: '$host, ${pingWords(s)}${inUse ? ', ${'in use'.t}' : ''}',
      onPressed: inUse || onPickAdded == null ? null : () => onPickAdded!(url),
      builder: (context, press) => Container(
        color: press.hovered || press.pressed ? t.color('app-paper-2') : null,
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 2),
        child: ExcludeSemantics(
          child: Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: relayHue(t, s))),
            SizedBox(width: t.space(2)),
            Expanded(child: Text(host, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: inUse ? 'semibold' : 'regular', color: t.color('app-ink')))),
            Text(pingWords(s), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
            SizedBox(width: t.space(2)),
            SizedBox(width: 16, child: inUse ? AppIcon(Lucide.check, size: 15, color: t.online) : null),
          ]),
        ),
      ),
    );
  }
}

/// The popunder's privacy switches: Mask my IP address (lib/ui/ip_mask.dart), and Route through Tor where this build
/// has Tor (lib/ui/tor_chip.dart), each with how it stands under it.
class PrivacyRows extends StatelessWidget {
  const PrivacyRows({super.key, required this.net, required this.tunnel, required this.onMask, required this.onTor});
  final Net net;
  final Tunnel tunnel;
  final void Function(bool on) onMask;
  final void Function(bool on) onTor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([net, tunnel]),
      builder: (context, _) {
        final tor = torChipState(tunnel);
        final torHue = switch (tor) {
          TorChipState.through => t.online,
          TorChipState.coming || TorChipState.stuck => t.warn,
          TorChipState.off => t.color('app-ink-3'),
        };
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _row(
            t,
            key: 'privacy-mask',
            icon: net.masked ? Lucide.shieldCheck : Lucide.eye,
            hue: net.masked ? t.online : t.color('app-ink-3'),
            label: ipMaskLabel.t,
            state: net.masked ? 'Masked'.t : 'Not masked'.t,
            on: net.masked,
            onChange: onMask,
          ),
          if (hideFromRelayOffered() && TorChip.offered(tunnel))
            _row(
              t,
              key: 'privacy-tor',
              icon: Lucide.onion,
              hue: torHue,
              label: 'Route through Tor'.t,
              state: tor == TorChipState.off ? null : (tunnelStatusWords(tunnel) ?? 'Through Tor'.t),
              on: tor != TorChipState.off,
              onChange: onTor,
            ),
        ]);
      },
    );
  }

  Widget _row(Tokens t, {required String key, required LucideIcon icon, required Color hue, required String label, String? state, required bool on, required void Function(bool) onChange}) => Padding(
        key: ValueKey(key),
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 2),
        child: Row(children: [
          AppIcon(icon, size: 16, color: hue),
          SizedBox(width: t.space(2)),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink'))),
              if (state != null) Text(state, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            ]),
          ),
          GlacierSwitch(key: ValueKey('$key-switch'), checked: on, onCheckedChange: onChange, ariaLabel: label),
        ]),
      );
}
