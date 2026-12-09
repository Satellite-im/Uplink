/// The VPN on the title strip (Matt, 2026-12-08: "the VPN toggle available as a VPN icon in the titlebar like the
/// shield, it should let the user choose their location and show it on the map when they connect and offer all the
/// locations we have with country flags"): a globe beside the relay's shield, in the online colour while the VPN is on
/// and with the flag of where this computer appears; pressed, a popunder like the shield's with the VPN's switch, the
/// map of every place it can leave through (the one chosen ringed, and while on, marked as where sites see you), each
/// place with its flag, city and ping to choose, this month's data, and a way to Settings › VPN.
///
/// What it does is lib/vpn/vpn.dart, the same [Vpn] as the Settings page's: choosing a place while on moves the
/// connection there.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../emoji_sets.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../kit/usage_meter.dart' show meterBytes;
import '../l10n/words.dart';
import '../net/official_relays.dart';
import '../platform_info.dart';
import '../vpn/vpn.dart';
import 'common.dart';
import 'nav_bar.dart' show HoverTip;
import 'relay_pill.dart' show pingWords, relayHue;
import 'settings.dart' show SettingsSectionScreen;
import 'shell.dart' show AppShell, AppShellState;
import 'world_tiles.dart';

/// The whole world as the relay map frames it (lib/ui/relay_web.dart).
const _world = WorldBox(west: -168, east: 180, north: 74, south: -50);

/// The country a VPN place is in, by its relay's code; empty where it isn't one of Uplink's relays.
String vpnCountryOf(VpnNodeInfo n) => officialRelayByCode(n.code)?.country ?? '';

/// Where a VPN place is on the map: its own place where the authority says it, else its relay's.
({double lon, double lat})? vpnPlaceOf(VpnNodeInfo n) {
  if (n.lon != null && n.lat != null) return (lon: n.lon!, lat: n.lat!);
  final r = officialRelayByCode(n.code);
  return r == null ? null : (lon: r.lon, lat: r.lat);
}

/// The face flags are drawn in: the emoji set chosen, and where that is the computer's own on Windows, whose emoji have
/// no flags, the app's Twemoji.
String? flagFamily(AppState? app) {
  final chosen = emojiFamilyOf(app?.emoji ?? 'system');
  if (chosen != null) return chosen;
  return PlatformInfo.isWindows ? 'Ghost Emoji Twemoji' : null;
}

/// How the VPN stands, said short: on with its city, connecting, waiting for the wallet, or off.
String vpnPillWords(Vpn v) {
  if (!v.offered) return 'The VPN is coming soon on this device.'.t;
  final city = v.node?.city;
  return switch (v.phase) {
    VpnPhase.on => city == null ? 'VPN on'.t : 'On · {city}'.tf({'city': city}),
    VpnPhase.connecting => 'Connecting…'.t,
    VpnPhase.signing => 'Sign in your wallet'.t,
    VpnPhase.off => 'VPN off'.t,
  };
}

/// Opens Settings › VPN: in the app's frame where there is one, over [context]'s pages where not.
void openVpnSettings(BuildContext context) {
  final shell = AppShell.maybeOf(context) ?? AppShellState.live;
  if (shell != null && shell.mounted) return shell.settings('vpn');
  if (context.mounted) push<void>(context, (_) => const SettingsSectionScreen('vpn'));
}

class VpnPill extends StatefulWidget {
  const VpnPill({super.key, this.side = 28, required this.under, this.vpn, this.relays});
  final double side;

  /// The context under the strip, for Settings: the strip stands above the app's navigator.
  final BuildContext? Function() under;

  /// The app's own unless a test gives them.
  final Vpn? vpn;
  final OfficialRelays? relays;

  @override
  State<VpnPill> createState() => _VpnPillState();
}

class _VpnPillState extends State<VpnPill> {
  final _portal = OverlayPortalController(debugLabel: 'vpn popunder');
  final _link = LayerLink();
  final _focus = FocusNode(debugLabel: 'vpn popunder');
  FocusNode? _before;

  Vpn get _vpn => widget.vpn ?? Vpn.instance;
  OfficialRelays get _relays => widget.relays ?? OfficialRelays.instance;

  @override
  void initState() {
    super.initState();
    // What it last stood as (a place chosen, a connection held), so the globe says it before it is pressed.
    if (_vpn.offered) unawaited(_vpn.load());
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _toggle() {
    if (_portal.isShowing) {
      _hide();
    } else if (Overlay.maybeOf(context) != null) {
      _before = FocusManager.instance.primaryFocus;
      setState(_portal.show);
      // The places and this month's data, asked as it opens.
      if (_vpn.offered) {
        unawaited(() async {
          await _vpn.load();
          if (_vpn.nodes.isEmpty) await _vpn.loadNodes();
          await _vpn.refreshUsage();
        }());
      }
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

  double _cardWidth(BuildContext overlay) {
    final box = context.findRenderObject() as RenderBox?;
    final screen = MediaQuery.sizeOf(overlay).width;
    if (box == null || !box.hasSize) return 460;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final room = rtl ? screen - box.localToGlobal(Offset.zero).dx : box.localToGlobal(box.size.bottomRight(Offset.zero)).dx;
    return math.max(340, math.min(460, room - 12));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: _vpn,
      builder: (context, _) {
        final v = _vpn;
        final busy = v.phase == VpnPhase.connecting || v.phase == VpnPhase.signing;
        final hue = !v.offered ? t.color('app-ink-3') : (v.on ? t.online : (busy ? t.warn : t.color('app-ink-3')));
        final node = v.node;
        final flag = v.on && node != null ? countryFlag(vpnCountryOf(node)) : '';
        final words = vpnPillWords(v);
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
                      child: VpnCard(
                        width: _cardWidth(context),
                        vpn: v,
                        relays: _relays,
                        onSettings: () {
                          _hide();
                          final c = widget.under() ?? context;
                          if (c.mounted) openVpnSettings(c);
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child: CompositedTransformTarget(
              link: _link,
              child: HoverTip(
                message: words,
                below: true,
                end: true,
                child: GlacierPressable(
                  key: const ValueKey('vpn-pill'),
                  semanticLabel: 'VPN: {state}'.tf({'state': words}),
                  onPressed: _toggle,
                  builder: (context, press) {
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
                          color: t.color(press.pressed || open || press.hovered ? 'app-paper-3' : 'app-paper-2'),
                          borderRadius: BorderRadius.circular(widget.side / 2),
                          border: Border.all(color: v.on ? t.online.withValues(alpha: 0.6) : t.color('app-rule')),
                        ),
                        alignment: Alignment.center,
                        child: ExcludeSemantics(
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            AppIcon(Lucide.globe, key: ValueKey('vpn-pill-globe-${v.on ? 'on' : busy ? 'busy' : 'off'}'), size: 15, color: hue),
                            // Where this computer appears, while the VPN is on.
                            if (flag.isNotEmpty) ...[
                              SizedBox(width: t.space(1) + 2),
                              Text(flag, key: const ValueKey('vpn-pill-flag'), style: TextStyle(fontFamily: flagFamily(AppState.maybeOf(context)), fontSize: 13, height: 1.1)),
                            ],
                          ]),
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

/// The popunder under the globe: the switch and how the VPN stands, the map of every place it leaves through, the
/// places with their flags to choose, this month's data, and Settings › VPN.
class VpnCard extends StatelessWidget {
  const VpnCard({super.key, this.width = 460, required this.vpn, required this.relays, this.onSettings});
  final double width;
  final Vpn vpn;
  final OfficialRelays relays;

  /// Opens Settings › VPN; no row where null.
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final head = pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-3'));
    return ListenableBuilder(
      listenable: Listenable.merge([vpn, relays, vpn.wallet]),
      builder: (context, _) {
        final v = vpn;
        final busy = v.phase == VpnPhase.connecting || v.phase == VpnPhase.signing;
        final city = v.node?.city;
        final line = !v.offered
            ? 'The VPN is coming soon on this device.'.t
            : switch (v.phase) {
                VpnPhase.on => city == null ? 'Uplink\'s connections leave through an Uplink relay'.t : 'Uplink\'s connections leave through {city}'.tf({'city': city}),
                VpnPhase.signing => 'Your wallet asks you to sign once, to link it to your account. Nothing is spent.'.t,
                VpnPhase.connecting => city == null ? 'Connecting to the relay'.t : 'Connecting to {city}'.tf({'city': city}),
                VpnPhase.off => city == null ? 'Uplink\'s connections go out as usual'.t : 'Turn on to leave through {city}'.tf({'city': city}),
              };
        final u = v.usage;
        final family = flagFamily(AppState.maybeOf(context));
        return Container(
          key: const ValueKey('vpn-card'),
          width: width,
          padding: EdgeInsets.symmetric(vertical: t.space(2)),
          decoration: BoxDecoration(
            color: t.color('app-paper'),
            borderRadius: BorderRadius.circular(t.radius('lg')),
            border: Border.all(color: t.color('app-rule')),
            boxShadow: [BoxShadow(color: const Color(0x33000000), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // The switch, and how it stands.
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1)),
              child: Row(children: [
                busy
                    ? const GhostSpinner(size: 16)
                    : AppIcon(Lucide.globe, size: 16, color: v.on ? t.online : t.color('app-ink-3')),
                SizedBox(width: t.space(2)),
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(vpnPillWords(v), key: const ValueKey('vpn-card-state'), style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink'))),
                    Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                  ]),
                ),
                if (v.offered) GlacierSwitch(key: const ValueKey('vpn-card-switch'), checked: v.wanted || v.on, onCheckedChange: (on) => unawaited(on ? v.turnOn() : v.turnOff()), ariaLabel: 'VPN'),
              ]),
            ),
            if (v.problem != null)
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(1), t.space(3), 0),
                child: Text(vpnProblemWords(v.problem!), key: const ValueKey('vpn-card-problem'), style: pageText(t, t.fontSize('xs'), weight: 'medium', color: t.danger)),
              ),
            if (v.offered) ...[
              SizedBox(height: t.space(2)),
              Padding(padding: EdgeInsets.symmetric(horizontal: t.space(3)), child: VpnMap(vpn: v)),
              if (u != null)
                Padding(
                  key: const ValueKey('vpn-card-usage'),
                  padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(3), 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(t.radius('full')),
                      child: SizedBox(
                        height: 4,
                        child: Stack(fit: StackFit.expand, children: [
                          ColoredBox(color: t.color('app-paper-3')),
                          FractionallySizedBox(
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: u.limit <= 0 ? 0 : (u.used / u.limit).clamp(0.0, 1.0),
                            child: ColoredBox(color: u.spent ? t.danger : t.online),
                          ),
                        ]),
                      ),
                    ),
                    SizedBox(height: t.space(1)),
                    Text('{used} of {limit} used'.tf({'used': meterBytes(u.used), 'limit': meterBytes(u.limit)}), style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
                  ]),
                ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(3), t.space(3), t.space(1)),
                child: Text('Locations'.t, style: head),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 248),
                child: v.nodes.isEmpty
                    ? Padding(
                        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
                        child: Text(v.nodesAsked ? 'No relays offer the VPN yet'.t : 'Finding relays…'.t, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
                      )
                    : ListView(
                        key: const ValueKey('vpn-card-places'),
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        children: [for (final n in v.nodes) _place(context, v, n, family)],
                      ),
              ),
            ],
            if (onSettings != null) ...[
              Padding(padding: EdgeInsets.symmetric(vertical: t.space(2)), child: Container(height: 1, color: t.color('app-rule'))),
              GlacierPressable(
                key: const ValueKey('vpn-card-settings'),
                semanticLabel: 'VPN settings'.t,
                onPressed: onSettings,
                builder: (context, press) => Container(
                  color: press.hovered || press.pressed ? t.color('app-paper-2') : null,
                  padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
                  child: ExcludeSemantics(
                    child: Row(children: [
                      AppIcon(Lucide.settings, size: 16, color: t.color('app-ink-2')),
                      SizedBox(width: t.space(2)),
                      Expanded(child: Text('VPN settings'.t, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink')))),
                      AppIcon(Lucide.chevronRight, size: 15, color: t.color('app-ink-3')),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
        );
      },
    );
  }

  /// One place to leave through: its flag, its city, its ping, "Full" where it has no room, and a check on the one
  /// chosen. Pressed, it is chosen (and while on, the connection moves there).
  Widget _place(BuildContext context, Vpn v, VpnNodeInfo n, String? family) {
    final t = context.tokens;
    final chosen = v.node?.code == n.code;
    final relay = officialRelayByCode(n.code);
    final status = relay == null ? null : relays.statusOf(relay);
    final ping = relay == null ? '' : pingWords(status);
    final flag = countryFlag(vpnCountryOf(n));
    return GlacierPressable(
      key: ValueKey('vpn-place-${n.code}'),
      semanticLabel: [n.city, if (ping.isNotEmpty) ping, if (n.full) 'Full'.t, if (chosen) 'chosen'.t].join(', '),
      onPressed: chosen || n.full ? null : () => unawaited(v.choose(n.code)),
      builder: (context, press) => Container(
        color: press.hovered || press.pressed ? t.color('app-paper-2') : null,
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 2),
        child: ExcludeSemantics(
          child: Row(children: [
            SizedBox(
              width: 22,
              child: flag.isEmpty
                  ? AppIcon(Lucide.mapPin, size: 15, color: t.color('app-ink-3'))
                  : Text(flag, style: TextStyle(fontFamily: family, fontSize: 16, height: 1.1)),
            ),
            SizedBox(width: t.space(2)),
            Expanded(child: Text(n.city, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: chosen ? 'semibold' : 'regular', color: t.color(n.full ? 'app-ink-3' : 'app-ink')))),
            if (n.full)
              Text('Full'.t, style: pageText(t, t.fontSize('xs'), weight: 'medium', color: t.warn))
            else if (ping.isNotEmpty) ...[
              Container(width: 6, height: 6, decoration: BoxDecoration(shape: BoxShape.circle, color: relayHue(t, status))),
              SizedBox(width: t.space(1) + 2),
              Text(ping, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
            ],
            SizedBox(width: t.space(2)),
            SizedBox(width: 16, child: chosen ? AppIcon(Lucide.check, size: 15, color: v.on ? t.online : t.color('app-ink-2')) : null),
          ]),
        ),
      ),
    );
  }
}

/// Every place the VPN leaves through, on the map of the world: a dot each, the one chosen ringed, and while the VPN is
/// on, that one in the online colour with "You appear in {city}" beside it.
class VpnMap extends StatelessWidget {
  const VpnMap({super.key, required this.vpn});
  final Vpn vpn;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final v = vpn;
    final chosen = v.node;
    return AspectRatio(
      key: const ValueKey('vpn-map'),
      aspectRatio: _world.aspect,
      child: WorldMap(
        box: _world,
        land: t.color('app-ink').withValues(alpha: 0.1),
        border: t.color('app-ink').withValues(alpha: 0.12),
        over: (context, at) => LayoutBuilder(
          builder: (context, box) => Stack(clipBehavior: Clip.none, children: [
            for (final n in v.nodes)
              if (vpnPlaceOf(n) case final p? when n.code != chosen?.code) _dot(t, n, at(p.lon, p.lat), 7, t.color('app-ink-3').withValues(alpha: n.full ? 0.35 : 0.7)),
            if (chosen != null)
              if (vpnPlaceOf(chosen) case final p?) ..._here(context, chosen, at(p.lon, p.lat), box.maxWidth),
          ]),
        ),
      ),
    );
  }

  Widget _dot(Tokens t, VpnNodeInfo n, Offset at, double side, Color color) => Positioned(
        key: ValueKey('vpn-map-${n.code}'),
        left: at.dx - side / 2,
        top: at.dy - side / 2,
        width: side,
        height: side,
        child: Container(decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
      );

  /// The place chosen: ringed, and while on, said as where this computer appears.
  List<Widget> _here(BuildContext context, VpnNodeInfo n, Offset at, double width) {
    final t = context.tokens;
    final hue = vpn.on ? t.online : t.color('app-ink-2');
    const ring = 22.0;
    return [
      Positioned(
        key: const ValueKey('vpn-map-ring'),
        left: at.dx - ring / 2,
        top: at.dy - ring / 2,
        width: ring,
        height: ring,
        child: Container(
          decoration: BoxDecoration(shape: BoxShape.circle, color: hue.withValues(alpha: vpn.on ? 0.18 : 0.08), border: Border.all(color: hue.withValues(alpha: 0.8), width: 1.5)),
          alignment: Alignment.center,
          child: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: hue)),
        ),
      ),
      if (vpn.on)
        // Toward the middle of the map, so a place near its edge (Tokyo, Sydney, Seattle) keeps its words on it.
        Positioned(
          key: const ValueKey('vpn-map-here'),
          left: at.dx <= width * 0.6 ? at.dx + ring / 2 + 4 : null,
          right: at.dx > width * 0.6 ? width - at.dx + ring / 2 + 4 : null,
          top: at.dy - 9,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: 2),
            decoration: BoxDecoration(color: t.color('app-paper'), borderRadius: BorderRadius.circular(t.radius('full')), border: Border.all(color: hue.withValues(alpha: 0.6))),
            child: Text('You appear in {city}'.tf({'city': n.city}), style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink'))),
          ),
        ),
    ];
  }
}
