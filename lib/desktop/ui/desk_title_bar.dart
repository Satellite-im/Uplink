import '../../ui/souls.dart' show SoulsChip, showSouls;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../app_state.dart';
import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../../ui/nav_history.dart';
import '../../ui/dialup/bevel.dart' show DialupColors, isBevelChrome;
import '../../ui/feedback_screen.dart';
import '../../ui/relay_pill.dart';
import '../../ui/vpn_pill.dart';
import '../../platform_info.dart';
import '../../ui/window_chrome.dart';
import '../../ui/window_title.dart';
import 'windows_caption.dart';

/// The Mac window's title strip (Matt, 2026-11-19: "I want the top bar where we drag like the window titlebar to house
/// these buttons we can roll a custom titlebar if we need to that's a bit thicker to fit the content"): across the
/// whole window above every page, in the look's colours, the three window buttons centred at its left
/// (macos/Runner/MainFlutterWindow.swift places them by the height said here), in the middle the name of what is open
/// (the circle, the conversation, or the app's own with neither: lib/ui/window_title.dart), and the
/// app's own buttons at its right: Share feedback, and whatever else is put in [extras]. After the window's buttons,
/// Back and Forward (Matt, 2026-12-02: "add forward and back arrows to the titlebar section on the app and fully wire
/// the navigation functionality"): through the places the window has shown, as a browser's are
/// (lib/ui/nav_history.dart). Pressed and dragged anywhere else it moves the window; a double click zooms it, as a
/// title bar does ([WindowDragArea]).
class DeskTitleBar extends StatelessWidget {
  const DeskTitleBar({super.key, required this.navigator});

  /// The app's navigator: the strip stands above it, so what its buttons open goes there.
  final GlobalKey<NavigatorState> navigator;

  /// How tall the strip is: a little more than the Mac's own, to fit buttons.
  static const double height = 40;

  /// Counted up after a page comes to or goes from the app's navigator ([watch]): Back closes what is open on it (a
  /// drawer, a page over the whole window) before the window goes anywhere.
  static final ValueNotifier<int> rootChanged = ValueNotifier<int>(0);

  /// What the app's navigator is watched with, for [rootChanged].
  static NavigatorObserver watch() => NavTold(() => WidgetsBinding.instance.addPostFrameCallback((_) => rootChanged.value++));

  /// More buttons for the strip's right end, before Share feedback, each made with the app's navigator.
  static final List<Widget Function(BuildContext context, GlobalKey<NavigatorState> navigator)> extras = [];

  /// Whether signing up or in, or what comes before the app (linking a phone, the offer of an account, opening again),
  /// fills the window: the strip then holds the title alone, with the window's own buttons, none of the app's (Matt,
  /// 2026-12-10: "Don't show the titlebar stardust, share feedback or other controls on the sign up / onboarding
  /// flow"). Said by the computer's home (lib/desktop/main.dart, DeskHome), and as the app starts, before its first
  /// frame.
  static final ValueNotifier<bool> setup = ValueNotifier<bool>(false);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([MacChrome.covered, setup, MacChrome.onboarding]),
        // Nothing of it under a video at full screen, which is drawn over the pages below this strip alone. Bare over
        // a page of signing up that is open over the app too (the recovery words, MacChrome.onboarding).
        builder: (context, _) => MacChrome.covered.value ? const SizedBox.shrink() : _strip(context, bare: setup.value || MacChrome.onboarding.value > 0),
      );

  /// Back and Forward: each lit only while it has somewhere to go; then the list's toggle.
  Widget _arrows(BuildContext context) => ValueListenableBuilder<NavHistory?>(
        valueListenable: NavHistory.live,
        builder: (context, history, _) => ListenableBuilder(
          listenable: Listenable.merge([history, rootChanged]),
          builder: (context, _) {
            final nav = navigator.currentState;
            // Something on the app's navigator over the frame: Back closes it, and Forward waits.
            final over = history != null && (nav?.canPop() ?? false);
            return Row(mainAxisSize: MainAxisSize.min, children: [
              _Arrow(
                key: const ValueKey('desk-back'),
                icon: Lucide.chevronLeft,
                label: 'Back',
                onPressed: over ? () => nav?.maybePop() : (history?.canBack ?? false) ? () => history?.goBack?.call() : null,
              ),
              _Arrow(
                key: const ValueKey('desk-forward'),
                icon: Lucide.chevronRight,
                label: 'Forward',
                onPressed: !over && (history?.canForward ?? false) ? () => history?.goForward?.call() : null,
              ),
              // Show or hide the list, to the arrows' right (Matt, 2026-12-03: "add a sidebar toggle in the titlebar
              // to the right of the arrows"): as the keys do (KeyCommand.toggleSidebar), so only beside something
              // open on a wide window; lit while the list is put away.
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: _Arrow(
                  key: const ValueKey('desk-sidebar'),
                  icon: Lucide.panelLeft,
                  label: 'Show or hide the list',
                  on: history?.sideHidden ?? false,
                  onPressed: !over && (history?.canToggleSide ?? false) ? () => history?.toggleSide?.call() : null,
                ),
              ),
            ]);
          },
        ),
      );

  /// The strip; [bare] while signing up or in ([setup]): its title alone, between the window's own buttons and the end.
  Widget _strip(BuildContext context, {required bool bare}) {
    final t = context.tokens;
    final dialup = isBevelChrome(t);
    final ground = dialup ? DialupColors.of(t).chrome : t.color('glacier-bg');
    MacChrome.sayStrip(height: height, dark: ground.computeLuminance() < 0.4);
    final room = t.space(1);
    // On Windows the window's own three buttons at the end, the full height of the strip, and outside the part that
    // drags the window (lib/desktop/ui/windows_caption.dart); with them the strip starts with Back, a gap before it.
    final buttons = MacChrome.windowsButtons;
    final row = WindowDragArea(
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: buttons ? t.space(2) : MacChrome.stripStart, end: t.space(2)),
        child: Row(children: [
          if (!bare) _arrows(context),
          Expanded(
            child: Center(
              // The circle or conversation that is open, where one is, and the app's name otherwise (Matt,
              // 2026-11-24: "show the active circle or conversation name in the titlebar where the "ghost messaging"
              // title is"; lib/ui/window_title.dart). The window is told too, for the Window menu and Mission Control.
              child: ValueListenableBuilder<String?>(
                valueListenable: WindowTitle.now,
                builder: (context, open, _) {
                  final name = open ?? WindowTitle.app;
                  MacChrome.sayTitle(name);
                  return Text(name, key: const ValueKey('desk-title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color(open == null ? 'app-ink-3' : 'app-ink-2')));
                },
              ),
            ),
          ),
          if (!bare) ...[
            for (final make in extras) Padding(padding: EdgeInsetsDirectional.only(start: room), child: make(context, navigator)),
            // A shield, then the relay in use, its city and ping, pressed for privacy's switches and the map of every official relay, to move or to take it off the
            // strip (lib/ui/relay_pill.dart;
            // Matt, 2026-12-05: "add a status pill to the titlebar that we can hover to see all the offical relay status").
            // The VPN, a globe beside the shield, pressed for its switch, the places it leaves through with their flags,
            // and the map with where this computer appears (lib/ui/vpn_pill.dart; Matt, 2026-12-08).
            if (!PlatformInfo.isWeb) Padding(padding: EdgeInsetsDirectional.only(start: room), child: VpnPill(side: 28, under: () => navigator.currentContext)),
            if (!PlatformInfo.isWeb && relayPillShown(AppState.maybeOf(context))) Padding(padding: EdgeInsetsDirectional.only(start: room), child: RelayPill(side: 28, under: () => navigator.currentContext)),
            // IP masking and Tor are in the relay pill's popunder, behind its shield (Matt, 2026-12-07: "move ip masking,
            // onion router and the relay into one popunder that has a shield icon").
            // Souls, with their flame, beside Share feedback (lib/ui/souls.dart; Matt, 2026-11-19).
            Padding(
              padding: EdgeInsetsDirectional.only(start: room),
              child: SoulsChip(
                side: 28,
                onOpen: () {
                  final c = navigator.currentContext;
                  if (c != null) showSouls(c);
                },
              ),
            ),
            Padding(
              padding: EdgeInsetsDirectional.only(start: room),
              child: FeedbackButton(
                side: 28,
                onOpen: () {
                  final c = navigator.currentContext;
                  if (c != null) FeedbackButton.open(c);
                },
              ),
            ),
          ],
        ]),
      ),
    );
    return Container(
      key: const ValueKey('desk-title-bar'),
      height: height,
      decoration: BoxDecoration(color: ground, border: Border(bottom: BorderSide(color: t.color('app-rule')))),
      child: !buttons
          ? row
          : Stack(children: [
              Positioned.fill(
                child: Row(children: [
                  Expanded(child: row),
                  WindowsCaptionButtons(height: height - 1, ink: dialup ? DialupColors.of(t).onChrome : t.color('app-ink-2')),
                ]),
              ),
              // The top edge resizes the window, over the buttons too, as Windows' title bar's did.
              const Positioned(left: 0, right: 0, top: 0, child: WindowsTopEdge()),
            ]),
    );
  }
}

/// One of the strip's arrows (or the list's toggle): its sign alone, a disc under it while pressed or pointed at, or
/// while [on], faint with nowhere to go.
class _Arrow extends StatelessWidget {
  const _Arrow({super.key, required this.icon, required this.label, required this.onPressed, this.on = false});
  final LucideIcon icon;
  final String label;
  final VoidCallback? onPressed;
  final bool on;

  static const double side = 28;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final dialup = isBevelChrome(t);
    final off = onPressed == null;
    return GlacierPressable(
      onPressed: onPressed,
      semanticLabel: label.t,
      builder: (context, state) {
        final ink = dialup ? DialupColors.of(t).onChrome : t.color('app-ink-2');
        final lit = !off && (state.pressed || state.hovered);
        return GlacierFocusRing(
          visible: state.focused,
          radius: side,
          child: Container(
            width: side,
            height: side,
            decoration: BoxDecoration(shape: BoxShape.circle, color: (lit || (on && !off)) && !dialup ? t.color(state.pressed ? 'app-paper-3' : 'app-paper-2') : const Color(0x00000000)),
            alignment: Alignment.center,
            child: Opacity(opacity: off ? 0.35 : 1, child: AppIcon(icon, size: 18, color: ink)),
          ),
        );
      },
    );
  }
}
