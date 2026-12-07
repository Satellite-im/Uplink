/// Settings › Security as one short page of switches (Matt, 2026-12-05: "rework the security page to be smaller and
/// have more iconography and on off buttons like a vpn app as opposed to our long scrolling list"): a shield saying how
/// many protections are on, then a switch for each one. A row's press opens its own page, where what it does, what it
/// costs and its finer choices are (Encryption method, Mask my IP address, Lock the app).
///
/// The rows are the kit's, handed over in a [PaneLive], so Settings' search finds each one (Matt, 2026-12-05:
/// "Searching for Tor in the settings yields nothing").
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../app_lock/app_lock.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/net.dart' show Net;
import '../net/tunnel/tor_state.dart';
import '../net/tunnel/tunnel.dart';
import '../sms.dart';
import 'app_lock_ui.dart' show PinSetMode, PinSetScreen, appLockAfterWords;
import 'common.dart';
import 'hide_from_relay.dart';
import 'ip_mask.dart';
import 'post_quantum.dart';
import 'start_over_screens.dart' show startOverSection;

/// The protections the page has switches for, as they stand on this device: each on, off, or on its way (Tor finding
/// its way in).
enum ProtectionState { on, off, coming }

/// One protection as the shield draws it.
class Protection {
  const Protection(this.icon, this.state, {required this.label});
  final LucideIcon icon;

  /// As written; drawn in the language drawn.
  final String label;
  final ProtectionState state;
}

/// Each protection offered on this device, as it stands: post-quantum, the address masked from friends, hidden from
/// the relay too (not in a browser), and the app's lock (not in a browser).
List<Protection> protections({Net? net, Tunnel? tunnel, AppLock? lock}) {
  final n = net ?? Net.instance;
  final tu = tunnel ?? Tunnel.instance;
  final through = tu.on && tu.ready && tu.trouble == null && tu.torState != TorState.failed;
  return [
    Protection(Lucide.atom, postQuantumInUse(n) ? ProtectionState.on : ProtectionState.off, label: 'Post-quantum'),
    // Through Tor or another relay, nothing goes to a friend's device straight either (Direct is off), as the Mac's
    // bubble says too (IpMaskChip).
    Protection(Lucide.eyeOff, n.masked || through ? ProtectionState.on : ProtectionState.off, label: 'IP masked'),
    if (hideFromRelayOffered()) Protection(Lucide.hatGlasses, through ? ProtectionState.on : tu.on ? ProtectionState.coming : ProtectionState.off, label: 'Hidden from relay'),
    if (!Sms.browser) Protection(Lucide.lockKeyhole, (lock ?? AppLock.instance).isSet ? ProtectionState.on : ProtectionState.off, label: 'App lock'),
  ];
}

/// The Security row's line in Settings' list: how many are on.
String securitySummary() {
  final all = protections();
  return '{n} of {total} on'.tf({'n': all.where((p) => p.state == ProtectionState.on).length, 'total': all.length});
}

/// What everything on the page listens to.
Listenable get _everything => Listenable.merge([Net.instance, Tunnel.instance, if (!Sms.browser) AppLock.instance]);

/// The page: the shield, the switches. [open] opens a part's own page by its id, at a setting on it where given.
List<Widget> securityPage(BuildContext context, {required void Function(String id, {String? seek}) open}) => [
      const SecurityShield(),
      PaneLive(listenable: _everything, cards: () => _switches(context, open)),
      // Starting over with new keys (docs/COMPROMISE_RECOVERY.md, section 10): while Recovery.on, or once one is made.
      startOverSection(context),
    ];

Widget _icon(LucideIcon icon) => AppIcon(icon, size: 18);

/// The card of switches, as things stand now.
PaneSection _switches(BuildContext context, void Function(String id, {String? seek}) open) {
  final net = Net.instance;
  final tunnel = Tunnel.instance;
  final way = tunnel.way;
  final torOffered = tunnel.torOffered;
  final troubled = tunnel.trouble != null || tunnel.torState == TorState.failed;
  final through = tunnel.on && tunnel.ready && !troubled;
  final lock = Sms.browser ? null : AppLock.instance;

  Future<void> go(TunnelWay to) async {
    final problem = await chooseTunnel(context, to);
    if (problem != null && context.mounted) toast(context, tunnelSays(problem), tone: GlacierToastTone.danger);
  }

  return PaneSection(
    children: [
      SettingRow(
        key: const ValueKey('security-pq'),
        icon: _icon(Lucide.atom),
        label: 'Post-quantum encryption',
        hint: Text(net.postQuantum
            ? 'ML-KEM-768 beside P-256 for every message'.t
            : net.postQuantumElsewhere
                ? 'On, from another of your devices'.t
                : 'Off: P-256 alone, the smallest messages'.t),
        control: GlacierSwitch(checked: net.postQuantum, onCheckedChange: (v) => chooseEncryptionMethod(context, v), ariaLabel: 'Post-quantum encryption'),
        onPress: () => open('encryption-method'),
      ),
      SettingRow(
        key: const ValueKey('security-ip-mask'),
        icon: _icon(Lucide.eyeOff),
        label: ipMaskLabel,
        hint: Text(net.masked
            ? 'Friends see only the relay\'s address'.t
            : through
                ? 'Masked while you go through another relay or Tor'.t
                : 'Calls and links with friends can show your address'.t),
        control: GlacierSwitch(checked: net.masked, onCheckedChange: (v) => setIpMask(context, v), ariaLabel: ipMaskLabel),
        onPress: () => open('ip-mask'),
      ),
      if (hideFromRelayOffered()) ...[
        SettingRow(
          key: const ValueKey('security-tor'),
          icon: _icon(Lucide.hatGlasses),
          label: 'Route through Tor',
          hint: Text(way == TunnelWay.tor
              ? tunnelStatusWords(tunnel)!
              : torOffered
                  ? 'Hides your address from the relay too. Slower.'.t
                  : 'Not in Uplink on this device yet.'.t),
          control: GlacierSwitch(
            checked: way == TunnelWay.tor,
            onCheckedChange: torOffered || way == TunnelWay.tor ? (v) => unawaited(go(v ? TunnelWay.tor : TunnelWay.off)) : null,
            ariaLabel: 'Route through Tor',
          ),
          onPress: () => open('ip-mask', seek: 'Through Tor'.t),
        ),
        SettingRow(
          key: const ValueKey('security-hop'),
          icon: _icon(Lucide.route),
          label: 'Route through another relay',
          hint: Text(way == TunnelWay.hop ? tunnelStatusWords(tunnel)! : 'A second relay carries your connection, so yours never sees your address.'.t),
          control: GlacierSwitch(
            checked: way == TunnelWay.hop,
            onCheckedChange: (v) {
              if (!v) return unawaited(go(TunnelWay.off));
              // Its address is typed on its page the first time.
              if (tunnel.hop.isEmpty) return open('ip-mask', seek: 'Through another relay'.t);
              unawaited(go(TunnelWay.hop));
            },
            ariaLabel: 'Route through another relay',
          ),
          onPress: () => open('ip-mask', seek: 'Through another relay'.t),
        ),
      ],
      if (lock != null)
        SettingRow(
          key: const ValueKey('security-lock'),
          icon: _icon(Lucide.lockKeyhole),
          label: 'Lock the app',
          hint: Text(lock.isSet ? appLockAfterWords(lock.after) : 'A PIN when you open Uplink'.t),
          control: GlacierSwitch(
            checked: lock.isSet,
            // Set, or set aside, on the PIN's own page: setting it aside asks for it first.
            onCheckedChange: (v) => push<void>(context, (_) => PinSetScreen(lock: lock, mode: v ? PinSetMode.set : PinSetMode.off)),
            ariaLabel: 'Lock the app',
          ),
          onPress: () => open('app-lock'),
        ),
    ],
  );
}

/// The shield over the switches: how many protections are on, and a mark for each, lit while it is on.
class SecurityShield extends StatelessWidget {
  const SecurityShield({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: _everything,
      builder: (context, _) {
        final all = protections();
        final on = all.where((p) => p.state == ProtectionState.on).length;
        final whole = on == all.length;
        final hue = settingsHue(t);
        final side = t.lenOf('4.5rem');
        return Semantics(
          container: true,
          label: '${'End-to-end encrypted'.t}. ${'{n} of {total} protections on'.tf({'n': on, 'total': all.length})}',
          child: ExcludeSemantics(
            child: DecoratedBox(
              key: const ValueKey('security-shield'),
              decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('lg'))),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(5)),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: side,
                    height: side,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: settingsHueWash(t),
                      border: Border.all(color: hue.withValues(alpha: whole ? 0.9 : 0.35), width: t.lenOf('0.15rem')),
                    ),
                    alignment: Alignment.center,
                    child: AppIcon(whole ? Lucide.shieldCheck : Lucide.shield, size: side * 0.5, color: hue),
                  ),
                  SizedBox(height: t.space(3)),
                  Text('End-to-end encrypted'.t, textAlign: TextAlign.center, style: pageText(t, t.fontSize('xl'), weight: 'semibold', color: t.color('app-ink'))),
                  SizedBox(height: t.lenOf('0.2rem')),
                  Text(
                    '{n} of {total} protections on'.tf({'n': on, 'total': all.length}),
                    key: const ValueKey('security-count'),
                    textAlign: TextAlign.center,
                    style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2')),
                  ),
                  SizedBox(height: t.space(4)),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: t.space(2),
                    runSpacing: t.space(2),
                    children: [for (final p in all) _Mark(p)],
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One protection's mark under the shield: its icon and name, in the section's hue while on, faint while off.
class _Mark extends StatelessWidget {
  const _Mark(this.p);
  final Protection p;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final lit = p.state == ProtectionState.on;
    final ink = switch (p.state) {
      ProtectionState.on => settingsHue(t),
      ProtectionState.coming => t.warn,
      ProtectionState.off => t.color('app-ink-3'),
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1)),
      decoration: BoxDecoration(
        color: lit ? settingsHueWash(t) : t.color('app-paper-3'),
        borderRadius: BorderRadius.circular(t.radius('full')),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        p.state == ProtectionState.coming ? const GhostSpinner(size: 14) : AppIcon(p.icon, size: 14, color: ink),
        SizedBox(width: t.space(1)),
        Text(p.label.t, style: pageText(t, t.fontSize('sm'), weight: 'medium', color: lit ? t.color('app-ink') : t.color('app-ink-3'))),
      ]),
    );
  }
}
