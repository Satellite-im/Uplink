import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/lucide.g.dart';
import '../desktop/platform.dart';
import '../desktop/ui/windows_caption.dart';
import '../desktop/updates.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/required_version.dart';
import '../site.dart';
import '../sms.dart';
import 'computers.dart' show PairButton;
import 'update_banner.dart' show UpdateNotice;
import 'window_chrome.dart';

/// Over the whole app while this copy is older than the least version let on (lib/net/required_version.dart; Matt,
/// 2026-12-07: "Is there a way to force update all users"): what is wrong, and the one way on, the update. On a
/// computer [desk] is the app's own updater, which brings the update down and restarts into it by itself once it is
/// in place; Relaunch now is for where that waits on a press. On an Android phone it is the phone's updater
/// (android/.../Updater.kt), asked to fetch and install as the cover comes. Where neither can, Download opens
/// satellite.im. The app under it is kept as it is, out of reach, and is there again once the update is in.
class RequiredVersionGate extends StatefulWidget {
  const RequiredVersionGate({super.key, required this.child, this.desk, this.floor, this.dragStrip = false});
  final Widget child;
  final MacUpdates? desk;

  /// The least version's keeper: [RequiredVersion.instance] unless a test gives its own.
  final RequiredVersion? floor;

  /// A strip at the top to move the window by, and Windows' own window buttons, as the lock screen has: the cover
  /// lies over the title strip.
  final bool dragStrip;

  @override
  State<RequiredVersionGate> createState() => _RequiredVersionGateState();
}

class _RequiredVersionGateState extends State<RequiredVersionGate> {
  RequiredVersion get _floor => widget.floor ?? RequiredVersion.instance;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    _floor.addListener(_changed);
    widget.desk?.addListener(_changed);
    if (widget.desk == null) {
      UpdateNotice.instance
        ..listen()
        ..addListener(_changed);
    }
    _changed();
  }

  @override
  void dispose() {
    _floor.removeListener(_changed);
    widget.desk?.removeListener(_changed);
    UpdateNotice.instance.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    // A phone asks for the update once, as the cover first comes: the computer's updater fetches it by itself.
    if (_floor.behind && !_asked && widget.desk == null) {
      _asked = true;
      final phase = UpdateNotice.instance.update.phase;
      if (phase != 'ready' && phase != 'downloading' && phase != 'installing') unawaited(Sms.instance.updateCheck(install: true).catchError((_) {}));
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final behind = _floor.behind;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        ExcludeFocus(
          excluding: behind,
          child: IgnorePointer(ignoring: behind, child: ExcludeSemantics(excluding: behind, child: widget.child)),
        ),
        if (behind) Positioned.fill(child: _cover(context)),
      ],
    );
  }

  Widget _cover(BuildContext context) {
    final t = context.tokens;
    final pad = MediaQuery.paddingOf(context);
    final step = _step();
    Widget words(String s) => Padding(
          padding: EdgeInsets.only(bottom: t.space(3)),
          child: Text(s, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'), height: 1.45)),
        );
    return ColoredBox(
      key: const ValueKey('required-version-cover'),
      color: t.color('glacier-bg').withValues(alpha: 1),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: Stack(children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: EdgeInsetsDirectional.fromSTEB(t.space(6), pad.top + t.space(6), t.space(6), pad.bottom + t.space(6)),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: (box.maxHeight - pad.vertical - t.space(6) * 2).clamp(0, double.infinity)),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: t.lenOf('24rem')),
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('Update Uplink to keep going'.t, style: pageText(t, t.fontSize('lg'), weight: 'bold', color: t.color('app-ink'))),
                        SizedBox(height: t.space(3)),
                        words('This version no longer works with Uplink\'s relays. Update to keep sending and receiving messages.'.t),
                        if (step.said != null) words(step.said!),
                        if (step.progress != null)
                          Padding(
                            padding: EdgeInsets.only(bottom: t.space(3)),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: Container(
                                height: 4,
                                color: t.color('app-ink').withValues(alpha: 0.12),
                                alignment: AlignmentDirectional.centerStart,
                                child: FractionallySizedBox(widthFactor: step.progress!.clamp(0.04, 1.0), child: Container(color: t.color('app-ink'))),
                              ),
                            ),
                          ),
                        if (step.label != null) PairButton(key: const ValueKey('required-version-act'), label: step.label!, icon: Lucide.download, onPressed: step.act),
                        if (step.download) ...[
                          SizedBox(height: t.space(2)),
                          PairButton(key: const ValueKey('required-version-download'), label: 'Download', icon: Lucide.externalLink, quiet: true, onPressed: _download),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.dragStrip) const PositionedDirectional(start: 0, end: 0, top: 0, height: 40, child: WindowDragArea(child: SizedBox.expand())),
          if (widget.dragStrip && MacChrome.stripEnabled && MacChrome.windowsButtons) ...[
            PositionedDirectional(end: 0, top: 0, child: WindowsCaptionButtons(height: 40, ink: t.color('app-ink-2'))),
            const Positioned(left: 0, right: 0, top: 0, child: WindowsTopEdge()),
          ],
        ]),
      ),
    );
  }

  /// Where the update stands, as the cover says it: a line, how far down it is, the button and what it does, and
  /// whether satellite.im is offered.
  ({String? said, double? progress, String? label, VoidCallback? act, bool download}) _step() {
    final desk = widget.desk;
    if (desk != null) {
      return switch (desk.phase) {
        MacUpdatePhase.downloading => (said: 'Downloading the update'.t, progress: desk.progress, label: null, act: null, download: false),
        MacUpdatePhase.ready => (said: null, progress: null, label: 'Relaunch now', act: () => unawaited(desk.restart()), download: false),
        MacUpdatePhase.restarting || MacUpdatePhase.checking => (said: null, progress: null, label: null, act: null, download: false),
        MacUpdatePhase.failed || MacUpdatePhase.manual => (said: desk.problem, progress: null, label: 'Try again', act: () => unawaited(desk.check()), download: true),
        _ => (said: null, progress: null, label: 'Update now', act: () => unawaited(desk.check()), download: true),
      };
    }
    final u = UpdateNotice.instance.update;
    return switch (u.phase) {
      'downloading' => (said: 'Downloading the update'.t, progress: u.progress, label: null, act: null, download: false),
      'ready' => (said: null, progress: null, label: 'Relaunch now', act: () => unawaited(Sms.instance.updateInstall()), download: false),
      'installing' || 'checking' => (said: null, progress: null, label: null, act: null, download: false),
      'failed' => (said: null, progress: null, label: 'Try again', act: () => unawaited(Sms.instance.updateCheck(install: true)), download: true),
      _ => (said: null, progress: null, label: 'Update now', act: () => unawaited(Sms.instance.updateCheck(install: true)), download: true),
    };
  }

  void _download() {
    if (widget.desk != null) {
      unawaited(MacPlatform.openLink(siteUrl));
    } else {
      unawaited(Sms.instance.openLink(siteUrl).catchError((_) => false));
    }
  }
}
