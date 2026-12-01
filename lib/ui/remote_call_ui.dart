/// The remote control for a call on another of your devices (GMFB-67; lib/voice/remote_call.dart): over every page, a
/// pill saying which device the call is on, with its microphone at a press; pressed, a drawer with a large mute button
/// (Kevin: "a large control panel on my phone with a big mute button"), deafen, the volume there, Leave, and Switch to
/// this device ("don't forget a switch to this device button would be important").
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
import '../sms.dart' show Sms;
import '../voice/channels.dart';
import '../voice/remote_call.dart';
import 'circles/members_drawer.dart' show showMembersDrawer;
import 'common.dart';
import 'voice_screen.dart' show VolumeSlider;

/// "your Mac", "your Android phone".
String remoteDeviceWords(RemoteCallState s) => switch (s.deviceName) {
      'Mac' => 'your Mac'.t,
      'Windows PC' => 'your Windows PC'.t,
      'Linux PC' => 'your Linux PC'.t,
      'iPhone' => 'your iPhone'.t,
      'Android phone' => 'your Android phone'.t,
      'browser' => 'your browser'.t,
      _ => 'another of your devices'.t,
    };

/// Over every page while a call is on another of your devices and not on this one: the pill at the top, under the
/// note that a call moved away (CallMovedNote) where that is up too. Wrapped round the pages inside the app's toasts,
/// as CallMovedNote is.
class RemoteCallNote extends StatelessWidget {
  const RemoteCallNote({super.key, required this.child, this.remote, this.moved, this.navigator});
  final Widget child;

  /// The app's navigator, where this stands above it (round the pages in the app's builder): the drawer is opened in
  /// it. Where not given, the nearest one above.
  final GlobalKey<NavigatorState>? navigator;

  /// Given for a test or a picture; the app's own otherwise.
  final RemoteCall? remote;
  final MovedAway? moved;

  @override
  Widget build(BuildContext context) {
    final remote = this.remote ?? RemoteCall.instance;
    final moved = this.moved ?? Voice.instance.movedAway;
    return Stack(fit: StackFit.passthrough, alignment: AlignmentDirectional.topStart, children: [
      child,
      ListenableBuilder(
        listenable: Listenable.merge([remote, moved]),
        builder: (context, _) {
          final s = remote.shown;
          if (s == null) return const SizedBox.shrink();
          final t = context.tokens;
          // Under the moved note, where it is up: the two never lie on each other.
          final below = moved.value == null ? 0.0 : t.lenOf('3.75rem');
          return PositionedDirectional(
            start: t.space(4),
            end: t.space(4),
            top: t.space(2) + below + (MediaQuery.maybeViewPaddingOf(context)?.top ?? 0),
            child: Align(alignment: Alignment.topCenter, heightFactor: 1, child: RemoteCallPill(state: s, remote: remote, navigator: navigator)),
          );
        },
      ),
    ]);
  }
}

/// The pill: the device and the call, its microphone at a press, and a cross; pressed anywhere else, the drawer.
class RemoteCallPill extends StatelessWidget {
  const RemoteCallPill({super.key, required this.state, required this.remote, this.navigator});
  final RemoteCallState state;
  final RemoteCall remote;
  final GlobalKey<NavigatorState>? navigator;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = state;
    final ink = t.color('app-ink');
    return GlacierPressable(
      key: const ValueKey('remote-call-pill'),
      onPressed: () => unawaited(showRemoteCallPanel(navigator?.currentContext ?? context, remote: remote)),
      semanticLabel: 'In a call on {device}: {call}. Open the remote control'.tf({'device': remoteDeviceWords(s), 'call': s.channel.name}),
      builder: (context, state) => Container(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(1), t.space(1), t.space(1)),
        decoration: BoxDecoration(
          color: t.color('app-paper-2'),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: t.color('app-rule')),
          boxShadow: [BoxShadow(color: const Color(0x33000000), blurRadius: 18, offset: const Offset(0, 6))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AppIcon(LucideMore.phoneCall, size: 16, color: t.online, wash: false),
          SizedBox(width: t.space(2)),
          Flexible(
            child: Text(
              'In a call on {device} · {call}'.tf({'device': remoteDeviceWords(s), 'call': s.channel.name}),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: pageText(t, t.fontSize('sm'), weight: 'medium', color: ink),
            ),
          ),
          SizedBox(width: t.space(2)),
          IconTap(
            key: const ValueKey('remote-call-pill-mute'),
            icon: s.muted ? LucideMore.micOff : Lucide.mic,
            label: s.muted ? 'Unmute on {device}'.tf({'device': remoteDeviceWords(s)}) : 'Mute on {device}'.tf({'device': remoteDeviceWords(s)}),
            size: 16,
            box: t.lenOf('2rem'),
            color: s.muted ? t.danger : ink,
            onPressed: s.locked && s.muted ? null : () => remote.ask(s, 'mute', !s.muted),
          ),
          IconTap(key: const ValueKey('remote-call-pill-hide'), icon: Lucide.x, label: 'Not now', size: 16, box: t.lenOf('2rem'), onPressed: () => remote.hide(s)),
        ]),
      ),
    );
  }
}

/// The drawer: the call's remote control, for as long as the call is on the other device.
Future<void> showRemoteCallPanel(BuildContext context, {RemoteCall? remote}) {
  final r = remote ?? RemoteCall.instance;
  final s = r.shown;
  if (s == null) return Future.value();
  return showMembersDrawer(
    context,
    title: 'Remote control',
    subtitle: 'In a call on {device}'.tf({'device': remoteDeviceWords(s)}),
    mayAdd: false,
    list: (_) => RemoteCallPanel(remote: r, device: s.device),
  );
}

/// What the drawer holds: the big mute button, deafen and leave, the volume, and Switch to this device. Closes itself
/// once the call is no longer on that device (left, moved here, or not heard from).
class RemoteCallPanel extends StatelessWidget {
  const RemoteCallPanel({super.key, required this.remote, required this.device});
  final RemoteCall remote;
  final String device;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: remote,
      builder: (context, _) {
        final s = remote.elsewhere.where((x) => x.device == device).firstOrNull;
        if (s == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).maybePop();
          });
          return const SizedBox(height: 120);
        }
        return _Controls(state: s, remote: remote);
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.state, required this.remote});
  final RemoteCallState state;
  final RemoteCall remote;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = state;
    final ink = t.color('app-ink');
    final soft = t.color('app-ink-3');
    final big = t.lenOf('9rem');
    // Muted by a moderator: shown muted, and not unmuted from here.
    final canUnmute = !(s.locked && s.muted);
    final micColor = s.muted ? t.danger : t.online;
    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(5), t.space(4), t.space(5), t.space(5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(s.channel.name, key: const ValueKey('remote-call-name'), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: ink)),
        SizedBox(height: t.space(4)),
        // The big mute button.
        Center(
          child: GlacierPressable(
            key: const ValueKey('remote-call-mute'),
            onPressed: canUnmute ? () => remote.ask(s, 'mute', !s.muted) : null,
            semanticLabel: s.muted ? 'Unmute on {device}'.tf({'device': remoteDeviceWords(s)}) : 'Mute on {device}'.tf({'device': remoteDeviceWords(s)}),
            builder: (context, state) => AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: big,
              height: big,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: micColor.withValues(alpha: state.pressed ? 0.85 : 1),
                boxShadow: [BoxShadow(color: micColor.withValues(alpha: 0.35), blurRadius: 30, spreadRadius: 2)],
              ),
              child: Center(child: AppIcon(s.muted ? LucideMore.micOff : Lucide.mic, size: big * 0.4, color: const Color(0xFFFFFFFF), wash: false)),
            ),
          ),
        ),
        SizedBox(height: t.space(2)),
        Text(
          s.locked && s.muted ? 'Muted by a moderator'.t : (s.muted ? 'Muted'.t : 'Mic on'.t),
          key: const ValueKey('remote-call-mic-words'),
          textAlign: TextAlign.center,
          style: pageText(t, t.fontSize('md'), weight: 'semibold', color: s.muted ? t.danger : t.online),
        ),
        Text(
          !canUnmute ? 'Only a moderator can unmute you'.t : (s.muted ? 'Tap to unmute on {device}'.tf({'device': remoteDeviceWords(s)}) : 'Tap to mute on {device}'.tf({'device': remoteDeviceWords(s)})),
          textAlign: TextAlign.center,
          style: pageText(t, t.fontSize('sm'), color: soft),
        ),
        SizedBox(height: t.space(5)),
        Row(children: [
          Expanded(
            child: _Choice(
              key: const ValueKey('remote-call-deafen'),
              icon: s.deafened ? LucideMore.headphoneOff : LucideMore.headphones,
              label: s.deafened ? 'Undeafen'.t : 'Deafen'.t,
              on: s.deafened,
              onPressed: () => remote.ask(s, 'deafen', !s.deafened),
            ),
          ),
          SizedBox(width: t.space(3)),
          Expanded(
            child: _Choice(
              key: const ValueKey('remote-call-leave'),
              icon: LucideMore.phoneOff,
              label: 'Leave'.t,
              danger: true,
              onPressed: () => remote.ask(s, 'leave'),
            ),
          ),
        ]),
        SizedBox(height: t.space(5)),
        Row(children: [
          AppIcon(Lucide.volume2, size: 18, color: soft),
          SizedBox(width: t.space(3)),
          Expanded(
            child: VolumeSlider(
              key: const ValueKey('remote-call-volume'),
              value: s.volume / 100,
              label: 'Call volume on {device}'.tf({'device': remoteDeviceWords(s)}),
              onChanged: (v) => remote.ask(s, 'volume', (v * 100).round()),
            ),
          ),
          SizedBox(width: t.space(3)),
          SizedBox(width: t.lenOf('3rem'), child: Text('${s.volume}%', textAlign: TextAlign.end, style: pageText(t, t.fontSize('sm'), weight: 'medium', color: ink))),
        ]),
        // A browser has no calls yet (Sms.callsHere): there is nothing to switch to.
        if (Sms.callsHere) ...[
          SizedBox(height: t.space(5)),
          _Choice(
            key: const ValueKey('remote-call-switch'),
            icon: Lucide.arrowDownToLine,
            label: 'Switch to this device'.t,
            primary: true,
            onPressed: () async {
              final nav = Navigator.of(context);
              try {
                await remote.switchHere(s);
                if (nav.mounted) nav.maybePop();
              } catch (e) {
                if (context.mounted) toast(context, 'Couldn\'t join: $e', tone: GlacierToastTone.danger);
              }
            },
          ),
        ],
      ]),
    );
  }
}

/// A wide button in the drawer: deafen, leave, switch.
class _Choice extends StatelessWidget {
  const _Choice({super.key, required this.icon, required this.label, required this.onPressed, this.on = false, this.danger = false, this.primary = false});
  final LucideIcon icon;
  final String label;
  final VoidCallback? onPressed;
  final bool on, danger, primary;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final accent = t.color('app-accent');
    final ground = primary ? accent : (on ? t.color('app-ink') : t.color('app-paper-3'));
    final ink = primary ? t.color('app-on-accent') : (on ? t.color('app-paper') : (danger ? t.danger : t.color('app-ink')));
    return GlacierPressable(
      onPressed: onPressed,
      semanticLabel: label,
      builder: (context, state) => Container(
        height: t.lenOf('3.25rem'),
        decoration: BoxDecoration(color: ground.withValues(alpha: state.pressed ? 0.8 : 1), borderRadius: BorderRadius.circular(t.radius('lg'))),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          AppIcon(icon, size: 18, color: ink, wash: false),
          SizedBox(width: t.space(2)),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'semibold', color: ink))),
        ]),
      ),
    );
  }
}
