import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_type.dart';
import '../platform_info.dart';
import '../sms.dart';
import 'common.dart';
import '../l10n/words.dart';

/// What the update card and tab say, or null where there is nothing to say: no newer version, one being looked for,
/// or one the app is fetching by itself (Matt, 2026-12-01: "download the update automatically so the banner just says
/// relaunch now"): where automatic updates are on and this copy can put the update in place, nothing shows until it is
/// down, and then "Uplink 0.12.86 is ready" with Relaunch now. "Is out", with Update now, is for a copy that won't
/// fetch it by itself (automatic updates off, or a copy that can't replace itself). [short] leaves the app's name out,
/// for a column too narrow for it.
String? updateWords(UpdateState u, {bool short = false}) {
  final version = u.available;
  if (version == null || version.isEmpty) return null;
  final what = short ? version : 'Uplink $version';
  final fetchedByItself = u.auto && u.canInstall;
  return switch (u.phase) {
    'available' || 'downloading' when fetchedByItself => null,
    'available' => '$what is out',
    'ready' => '$what is ready',
    'downloading' => 'Getting $what${u.progress == null ? '' : ' · ${(u.progress! * 100).round()}%'}',
    'installing' => 'Installing $what…',
    _ => null,
  };
}

/// Where the app's update stands, heard once for every place that shows it: the card at the top of the list
/// ([UpdateCard]) and, on a computer, the tab over the box a message is written in ([UpdateTab]).
class UpdateNotice extends ChangeNotifier {
  UpdateNotice._();
  static final instance = UpdateNotice._();

  UpdateState _update = const UpdateState();
  UpdateState get update => _update;
  StreamSubscription<UpdateState>? _sub;

  /// How many compose boxes on the screen carry the tab now: while one does, the list's card stands aside for it.
  int _tabs = 0;
  bool get tabShown => _tabs > 0;

  Object? _from;

  /// Begins hearing it (once for the app's updates), and asks where it stands now, as each card or tab comes.
  void listen() {
    final updates = Sms.instance.updates;
    if (!identical(_from, updates)) {
      unawaited(_sub?.cancel());
      _from = updates;
      _sub = updates.stream.listen(_heard);
    }
    Sms.instance.update().then(_heard).catchError((_) {});
  }

  void _heard(UpdateState u) {
    _update = u;
    notifyListeners();
  }

  void _tab(int by) {
    _tabs += by;
    // Told as a tab comes and goes, which is during a build: the card hears of it after the frame, and a frame is
    // asked for so it is drawn again at once (a tab going is often the last change of all on the screen).
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => notifyListeners())
      ..ensureVisualUpdate();
  }

  /// Puts it away for this version ([AppState] `update_dismissed`): it comes back for the next.
  void dismiss(AppState app) => app.set('update_dismissed', _update.available ?? '');

  /// Whether there is something to say that hasn't been put away.
  bool shownIn(AppState app) => updateWords(_update) != null && app.choice('update_dismissed', '') != _update.available;

  /// Update now, or Relaunch now once it is in place.
  void act() => _update.phase == 'ready' ? Sms.instance.updateInstall() : Sms.instance.updateCheck(install: true);

  /// A test's or a picture's: as if the app had said [u].
  @visibleForTesting
  void debugSet(UpdateState u) => _heard(u);
}

/// Whether this is a computer's app, where the update shows over the compose box (Matt, 2026-12-01: "show new updates
/// like the screenshot ... it should show above the compose bar on desktop").
bool get updatesOverComposer => PlatformInfo.isMacOS || PlatformInfo.isWindows || PlatformInfo.isLinux;

/// The indigo to violet to pink the update is drawn in: the one thing on the page that is not the page's own colours.
const updateGradient = LinearGradient(begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd, colors: [Color(0xFF4F5BD5), Color(0xFF8B5CF6), Color(0xFFEC4899)]);

/// At the top of the list of conversations, above its title and search, while a newer Uplink is waiting
/// (Matt, 2026-11-14: "move the update banner on desktop and mobile to show at the top of the sidebar above where it
/// says messages and has the search bar"): what version, Update now, and a cross. It is part of the list's column, so
/// it pushes the title down rather than lying over anything, and where the list stands beside a pane (a computer, a
/// folding phone opened out) it is as wide as the list. It used to hang over every page's content under its header.
/// The look itself is asked for as each page opens ([UpdateWatch]); this draws what it found. Put away with its
/// cross, it stays away for that version and comes back for the next.
class UpdateCard extends StatefulWidget {
  const UpdateCard({super.key});

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  UpdateState get _update => UpdateNotice.instance.update;

  @override
  void initState() {
    super.initState();
    UpdateNotice.instance
      ..listen()
      ..addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    UpdateNotice.instance.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final t = context.tokens;
    final words = updateWords(_update);
    // On a computer, while a compose box carries it as its tab, it is said there and not twice.
    final show = words != null && app.choice('update_dismissed', '') != _update.available && !(updatesOverComposer && UpdateNotice.instance.tabShown);
    final busy = _update.phase == 'downloading' || _update.phase == 'installing';
    const white = Color(0xFFFFFFFF);
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !show
          ? const SizedBox(width: double.infinity)
          : LayoutBuilder(builder: (context, box) {
              // In a column that narrow the app's name is left out, so the words and the button still fit.
              final narrow = box.maxWidth < t.lenOf('24rem');
              final said = updateWords(_update, short: narrow);
              return Padding(
                // As wide as the search field and the cards under it.
                padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(2), t.space(2), 0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    // Indigo to violet to pink: the one thing on the page that is not the page's own colours.
                    gradient: updateGradient,
                    borderRadius: BorderRadius.circular(t.radius('xl')),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(t.radius('xl')),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(1), t.space(2)),
                        child: Row(children: [
                          Container(
                            width: t.lenOf('2rem'),
                            height: t.lenOf('2rem'),
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x33FFFFFF)),
                            alignment: Alignment.center,
                            child: AppIcon(busy ? Lucide.download : Lucide.sparkles, size: 16, color: white, wash: false),
                          ),
                          SizedBox(width: t.space(2)),
                          Expanded(child: Text(said ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: white, height: 1.25))),
                          if (!busy)
                            GlacierPressable(
                              key: const ValueKey('update-card-act'),
                              onPressed: UpdateNotice.instance.act,
                              semanticLabel: _update.phase == 'ready' ? 'Relaunch now' : 'Update now',
                              builder: (context, state) => Container(
                                margin: EdgeInsetsDirectional.only(start: t.space(2)),
                                padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
                                decoration: BoxDecoration(color: white.withValues(alpha: state.pressed ? 0.8 : 1), borderRadius: BorderRadius.circular(t.lenOf('1rem'))),
                                child: Text(_update.phase == 'ready' ? 'Relaunch now'.t : 'Update now'.t, style: pageText(t, t.fontSize('sm'), weight: 'bold', color: const Color(0xFF4F3FC4))),
                              ),
                            ),
                          // Put away at any time, a download going on behind it or not: it stays away for this
                          // version and comes back for the next.
                          IconTap(icon: Lucide.x, label: 'Not now', size: 18, box: t.lenOf('2.5rem'), color: white, onPressed: () => UpdateNotice.instance.dismiss(app)),
                        ]),
                      ),
                      if (_update.phase == 'downloading')
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(widthFactor: (_update.progress ?? 0.04).clamp(0.04, 1.0), child: Container(height: 3, color: white)),
                        ),
                    ]),
                  ),
                ),
              );
            }),
    );
  }
}

/// Asks for a look for a newer version each time a page opens or is come back to. Android answers no oftener than
/// every five minutes (Updater.pageCheck), so walking through the app is one question to the site, not one a page.
class UpdateWatch extends NavigatorObserver {
  void _look(Route<dynamic>? route) {
    if (route is PageRoute) Sms.instance.updateOnPage().catchError((_) {});
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _look(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _look(previousRoute);
}

/// On a computer, the update as a tab tucked behind the top of the box a message is written in (Matt, 2026-12-01: "show
/// new updates like the screenshot (but keep our cool gradients and iconography) it should show above the compose
/// bar on desktop"): the card's gradient and sparkles, what version and where it stands, Relaunch now once it is in
/// place (Update now before), and a cross that puts it away for that version, as the card's does. The box is drawn
/// over its lower edge ([overlap]), so the two read as one. [child] is the box; with nothing to say it is the box alone.
class UpdateTab extends StatefulWidget {
  const UpdateTab({super.key, required this.child});
  final Widget child;

  /// How far the box lies over the tab's foot.
  static double overlap(Tokens t) => t.lenOf('1.375rem');

  @override
  State<UpdateTab> createState() => _UpdateTabState();
}

class _UpdateTabState extends State<UpdateTab> {
  @override
  void initState() {
    super.initState();
    UpdateNotice.instance
      ..listen()
      ..addListener(_changed)
      .._tab(1);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    UpdateNotice.instance
      ..removeListener(_changed)
      .._tab(-1);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final t = context.tokens;
    final notice = UpdateNotice.instance;
    final u = notice.update;
    final show = notice.shownIn(app);
    final busy = u.phase == 'downloading' || u.phase == 'installing';
    const white = Color(0xFFFFFFFF);
    final overlap = UpdateTab.overlap(t);
    final strip = t.lenOf('2.75rem');
    final radius = BorderRadius.vertical(top: Radius.circular(t.lenOf('1.375rem')));
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: !show
          ? widget.child
          : Stack(children: [
              // The tab, under the box: its top line is all that shows.
              PositionedDirectional(
                start: t.space(1),
                end: t.space(1),
                top: 0,
                height: strip + overlap,
                child: DecoratedBox(
                  key: const ValueKey('update-tab'),
                  decoration: BoxDecoration(gradient: updateGradient, borderRadius: radius),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: Stack(children: [
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        top: 0,
                        height: strip,
                        child: Padding(
                          padding: EdgeInsetsDirectional.fromSTEB(t.space(2), 0, t.space(1), 0),
                          child: Row(children: [
                            Container(
                              width: t.lenOf('1.75rem'),
                              height: t.lenOf('1.75rem'),
                              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x33FFFFFF)),
                              alignment: Alignment.center,
                              child: AppIcon(busy ? Lucide.download : Lucide.sparkles, size: 14, color: white, wash: false),
                            ),
                            SizedBox(width: t.space(2)),
                            Expanded(
                              child: Text(
                                updateWords(u) ?? '',
                                key: const ValueKey('update-tab-words'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: white),
                              ),
                            ),
                            if (!busy)
                              GlacierPressable(
                                key: const ValueKey('update-tab-act'),
                                onPressed: notice.act,
                                semanticLabel: u.phase == 'ready' ? 'Relaunch now' : 'Update now',
                                builder: (context, state) => Padding(
                                  padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: t.space(1)),
                                  child: Text(
                                    u.phase == 'ready' ? 'Relaunch now'.t : 'Update now'.t,
                                    style: pageText(t, t.fontSize('sm'), weight: 'bold', color: white.withValues(alpha: state.pressed ? 0.75 : 1))
                                        .copyWith(decoration: TextDecoration.underline, decorationColor: white, decorationThickness: 1.6),
                                  ),
                                ),
                              ),
                            IconTap(key: const ValueKey('update-tab-close'), icon: Lucide.x, label: 'Not now', size: 16, box: t.lenOf('2rem'), color: white, onPressed: () => notice.dismiss(app)),
                          ]),
                        ),
                      ),
                      // How far the download is, along the strip's foot, just above the box.
                      if (u.phase == 'downloading')
                        PositionedDirectional(
                          start: 0,
                          end: 0,
                          top: strip - 3,
                          height: 3,
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: FractionallySizedBox(widthFactor: (u.progress ?? 0.04).clamp(0.04, 1.0), child: const ColoredBox(color: Color(0xCCFFFFFF))),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
              // The box itself, over the tab's foot.
              Padding(padding: EdgeInsets.only(top: strip), child: widget.child),
            ]),
    );
  }
}
