import '../kit/semantic_colors.dart';
import '../analytics/analytics.dart' show AnalyticsWatch, UsageLayer;
import '../circles/circles.dart';
import '../circles/pending_link.dart';
import '../desktop/links.dart' show DeskLinks;
import '../desktop/platform.dart' show MacPlatform;
import 'add_me.dart' show askToAdd;
import 'circle_fallback_ui.dart' show askCircleRelayDirect;
import '../circles/invite_word.dart';
import '../invites/invite_relay.dart' show InviteRelayError;
import 'whats_new.dart' show showWhatsNewIfUpdated;
import 'stardust_guide.dart' show showStardustGuideIfDue;
import 'pack_gift.dart' show showPackGiftsIfDue;
import 'circles/blend_invite.dart' show openBlendInvite;
import 'circles/alpha_invite.dart' show AlphaInviteBanner;
import 'username_prompt.dart' show maybePromptUsername;
import 'circles/circle_invite_card.dart' show CircleInviteBanner, circleLinkElsewhere;
import 'circles/circle_dock.dart';
import 'special_badges.dart' show uplinkLogoIcon;
import 'circles/circle_screen.dart';
import 'circles/members_drawer.dart' show CircleMembersAside;
import 'circles/new_circle.dart';
import 'split_handle.dart';
import 'window_chrome.dart';
import 'nav_history.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart' show kBackMouseButton, kForwardMouseButton;
import 'dart:async';
import 'dart:math' as math;
import '../platform_info.dart';

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show Brightness, SystemUiOverlayStyle, HardwareKeyboard, KeyDownEvent, KeyEvent, KeyRepeatEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../me/me.dart';
import '../app_lock/app_lock.dart';
import '../app_state.dart';
import '../market/market_state.dart';
import '../plugins/pack/pack.dart' show InstalledPlugins, PackNotice, registryIdOf;
import 'market/marketplace_screen.dart';
import '../art/app_icon.dart';
import '../art/loading_logo.dart';
import '../art/lucide.g.dart';
import '../kit/settings_type.dart';
import '../friends/buddies.dart';
import '../net/circle_fallback.dart';
import '../net/name_watch.dart';
import 'name_watch_words.dart';
import '../sms.dart';
import '../sounds.dart';
import 'common.dart';
import 'new_group.dart';
import '../art/lucide_more.dart';
import 'call_float.dart' show CallFloatLayer;
import 'call_mini.dart' show toggleCallMini;
import '../desktop/mini_window.dart' show CallMini;
import 'voice_screen.dart';
import 'space_designs/space_design.dart';
import 'space_groups_ui.dart';
import '../voice/channels.dart';
import '../voice/friend_calls.dart';
import '../voice/open_space.dart' show OpenSpaces;
import '../voice/voice.dart' show VoiceChannel;
import 'compose.dart';
import 'dialup/dialup.dart';
import 'contacts.dart';
import 'conversations.dart';
import 'launch_gate.dart' show PhoneSplash;
import 'nav_bar.dart';
import 'nav_rail.dart';
import 'files_space/my_files.dart' show MyFilesScreen;
import 'wallet/wallet_home.dart' show WalletHome;
import '../account/account.dart' show Account;
import '../files/drive.dart' show Drive;
import 'profile.dart' show openProfileEditor;
import 'profile_bubble.dart' show ProfilePanel;
import 'nav_style.dart';
import 'settings.dart';
import 'settings_shortcuts.dart' show KeyRecorder;
import 'settings_panes.dart' show settingsGroupLabel, settingsSections;
import 'swipe_back.dart';
import 'notes_screen.dart';
import 'tldr_dashboard.dart' show TldrPane, TldrSwitch;
import '../keys.dart';
import '../inbox/inbox.dart';
import '../inbox/workspaces.dart';
import 'workspace/workspace_screen.dart';
import '../l10n/words.dart';
import '../store_build.dart';

/// The app's one frame, on the phone and on a computer alike (Matt, 2026-11-14: "Unify the UI experience to match on
/// desktop and mac as well the desktop app should get all featues its missing from mobile and thr mobile app should
/// gain the nav from desktop").
///
/// The list of conversations (lib/ui/conversations.dart) and, beside it, a pane for what is opened from it: a
/// conversation, a new message, Settings. In a window [wideAt] wide or wider (a computer's, a tablet's, a folding
/// phone opened out) both are on the screen, the list down the side as the Mac's first had it; the conversation
/// open is marked in the list and draws no way back, since there is nowhere to go back to. In a narrower one (a
/// phone, a folding phone's cover) the list is the screen and what is opened slides over it, with its way back.
///
/// It is the same list and the same pane either way, each kept where it is as the window changes: a conversation
/// open on a folding phone's cover, a message half written in it, is still open and half written when the phone is
/// opened out, with the list now beside it.
///
/// Both are navigators. What a page in the pane opens (a contact's page, a picture, a sheet) opens over it in the
/// pane; the Archived list opens over the list in the list's place. Android's back closes what is in the pane
/// first, then goes back in the list, then leaves the app.
///
/// The way round is the pill floating at the list's foot (lib/ui/nav_bar.dart), the one the Mac's sidebar has: a
/// new chat, the messages, the contacts, the archive with how many are in it, Settings. A new chat and the contacts
/// open in the pane; Messages, Archive and Settings are the list's place itself: the conversations, the archived ones,
/// or Settings' sections, with the page of the section chosen in the pane. The plugins are Settings' too, its Plugins
/// ([plugins]).
///
/// On a wide phone (a folding phone opened out, a tablet) the pill is not at the list's foot: it stands up at the
/// foot of a strip of its own down the window's right, as Ghost.md's dock does there (Matt, 2026-11-14: "on wider
/// phones like my fold 8 make the navbar render vertically condensed on the right of the screen like we do in ghost
/// markdown"). Ghost.md's floats over its page; here it is given the strip, [NavPill.railWidth] wide, and the pane
/// ends where the strip begins, because a conversation's Send button and its newest messages are in the very corner
/// a floating one would cover. A computer keeps the pill along its sidebar's foot, as Matt asked for there.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.status, this.nothing, this.paneObservers = const []});

  /// Kept under the list's search field: on a computer, how the phone is connected.
  final Widget? status;

  /// What the pane says while nothing is open in it and the window is wide. "Choose a conversation" where not given.
  final WidgetBuilder? nothing;

  /// Told of the pages that open in the pane: the look for a newer version (lib/ui/update_banner.dart).
  final List<NavigatorObserver> paneObservers;

  /// How wide a window is, in logical pixels, before the list and the pane stand side by side. A phone held
  /// upright is 360 to 430; a folding phone opened out is 700 or more.
  static const wideAt = 640.0;

  /// On Android the strip under the status bar is one tone across the whole window, the rail's ([_StatusStrip]);
  /// elsewhere it is as it was. Asked of the target platform, which a test may set, and never in a browser.
  static bool get androidBar => !PlatformInfo.isWeb && defaultTargetPlatform == TargetPlatform.android;

  /// How much of a wide window the list takes: as the Mac's has it, less where the window is only just wide.
  /// At least wide enough for the list's toggle and its filter side by side (Matt, 2026-11-14: "the sidebar needs to
  /// be at least wide enough to show the segmented toggles and the filter").
  /// How wide the room beside a rail must be (the window, less the navigation rail where there is one) for a
  /// circle's members to stand beside the chat as a third column, the list and the chat being the other two. In a
  /// narrower one they are behind the members button and open over the page's end, as on a phone (Matt, 2026-12-07:
  /// "on the galaxy fold 8 the members list shouldn't show when unfolded it's still too narrow of a screen for three
  /// panels"): an unfolded Galaxy Z Fold 8 is 933 across on its side and 704 upright. A computer's window and a
  /// tablet on its side are wider than this, and keep the three.
  static const membersBesideAt = 1000.0;

  static double sideWidth(double width) => (width * 0.4).clamp(320.0, 380.0);

  /// The list's width where the person has dragged it (lib/ui/split_handle.dart; Matt, 2026-11-17: "add a handle to
  /// resize the sidebar and the main chat page ... like claude has"): from 260, so a narrow list is still a list, to
  /// what leaves the pane 360, so a conversation is still readable beside it.
  static double sideWidthAt(double width, double? dragged) {
    if (dragged == null) return sideWidth(width);
    final most = (width - 360.0).clamp(260.0, double.infinity);
    return dragged.clamp(260.0, most);
  }

  /// The narrowest a circle's members are dragged beside the chat: a name is still read beside its face.
  static const membersLeast = 200.0;

  /// How wide a circle's members are beside the chat (CircleMembersAside): as the aside is made, or where the person
  /// has dragged the line between them (lib/ui/split_handle.dart; Matt, 2026-12-04: "allow resizing the members list
  /// aside like the sidebar"), from [membersLeast] to what leaves the chat 360 of the [room] the two share, the line
  /// between them counted, so what is said is still readable beside it.
  static double membersWidthAt(Tokens t, double room, double? dragged) {
    if (dragged == null) return CircleMembersAside.widthOf(t);
    final most = (room - 360.0 - 1).clamp(membersLeast, double.infinity);
    return dragged.clamp(membersLeast, most);
  }

  /// How wide a thread in the aside is beside the chat (ThreadAside): as the aside is made for a pane [room] wide
  /// ([ShellAside.widthIn]), or where the person has dragged the line between them (Matt, 2026-12-10: "make the thread
  /// aside resizable like the member list"), from [ShellAside.least] to what leaves the chat 360, the line counted.
  static double threadWidthAt(double room, double? dragged) {
    if (dragged == null) return ShellAside.widthIn(room);
    final most = (room - 360.0 - 1).clamp(ShellAside.least, double.infinity);
    return dragged.clamp(ShellAside.least, most);
  }

  /// The list, or the pane, as a part of the accessibility tree of its own, in a browser. Every page in either has a
  /// barrier under it that takes out of that tree whatever was drawn before it, and with nothing between them the
  /// pane's reached the list and the list's reached the rail: neither could be found by a screen reader, or by a
  /// script driving the page (tool/web/e2e.mjs). On the other platforms the tree is left as it has been.
  static Widget _apart(Widget pages) => PlatformInfo.isWeb ? Semantics(container: true, child: pages) : pages;

  /// What the pane shows now, by the name it was shown with ("inbox:slack:T1-C1"), or null: for a list that marks the
  /// row open (a workspace's, lib/ui/workspace/workspace_screen.dart).
  static final paneShown = ValueNotifier<String?>(null);

  /// The shell this page is in, to open things with; null on a page shown with none (a test of one screen).
  static AppShellState? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<_ShellScope>()?.shell;

  /// Whether the list and the pane are side by side. The page asking is built again when that changes.
  static bool wideOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_ShellScope>()?.wide ?? false;

  /// Opens [builder]'s page over the page [context] is on, in the navigator it is in, slid in from the end as [push]
  /// does (still under Dial-Up's look), and where it is over the list a finger can pull it back off, as the pane's own
  /// pages can (SwipeBackRoute, GMFB-79): Plugins' pages over its list (lib/ui/market/marketplace_screen.dart), which
  /// were the Marketplace's own pane pages, and swiped off, until it was Settings › Plugins (review, 2026-12-04).
  static Future<T?> pushOver<T>(BuildContext context, WidgetBuilder builder) {
    final still = isBevelChrome(context.tokens);
    return Navigator.of(context).push<T>(SwipeBackRoute<T>(
      transitionDuration: still ? Duration.zero : const Duration(milliseconds: 260),
      reverseTransitionDuration: still ? Duration.zero : const Duration(milliseconds: 220),
      pageBuilder: (context, _, _) => builder(context),
      transitionsBuilder: AppShellState._slide,
      swipeable: AppShellState._overList,
    ));
  }

  /// What is in the aside at the window's end, by its [ShellAside.id] (a thread's: lib/ui/thread_aside.dart); null
  /// with nothing there or no shell. The page asking is built again when that changes.
  static String? asideOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_ShellScope>()?.aside;

  /// Whether the pill stands up at the window's right, not along the list's foot: a wide phone's window, tall
  /// enough for it. The page asking is built again when that changes.
  static bool railOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_ShellScope>()?.rail ?? false;

  /// How much of its end a list in the list's place leaves clear for the pill: the pill's own height and room
  /// where it floats there, a step where it stands at the window's right instead.
  static double pillRoom(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_ShellScope>();
    final t = context.tokens;
    // Dial-Up's taskbar stands under the list rather than floating over it: the list's own well ends above it. With
    // the rail there is no taskbar, and the well runs to the window's foot as the pane beside it does.
    // Beside the rail with your profile panel laid over the list's foot (ProfilePanel), its room, under every look.
    // And the fade over it: at their end what is last stands clear of the fade, and only what scrolls on fades.
    if (scope?.panel ?? false) return ProfilePanel.roomOf(t) + (isBevelChrome(t) ? 0 : ProfilePanel.fadeOf(t));
    if (isBevelChrome(t)) return (scope?.rail ?? false) ? 0 : NavPill.taskbarHeight;
    if (scope?.rail ?? false) return t.space(4);
    // Stood up in the list's corner: the list's last rows scroll clear of the whole column, as Ghost.md's pages
    // keep room for its dock.
    if (scope?.docked ?? false) return NavPill.railHeight(t, scope!.rings);
    return NavPill.clearance(t);
  }

  /// Whether the pill stands up in the corner of a phone's narrow screen (a folding phone folded), floating over
  /// the list's end as Ghost.md's dock floats over its page. The page asking is built again when that changes.
  static bool dockedOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_ShellScope>()?.docked ?? false;

  /// The conversation open in the pane, or null. The page asking is built again when that changes.
  static int? threadOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_ShellScope>()?.thread;

  /// What else is open in the pane by its name (a Signal or Telegram chat: `inbox:<network>:<chat>`), or null. The
  /// page asking is built again when that changes.
  static String? showingOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_ShellScope>()?.showing;

  /// What is kept under the list's search field ([status]), or null.
  static Widget? statusOf(BuildContext context) => context.getInheritedWidgetOfExactType<_ShellScope>()?.shell.widget.status;

  @override
  State<AppShell> createState() => AppShellState();
}

/// How large the pill is once the list under it is scrolled down, of its own size: Ghost.md's dock's
/// (lib/shell/page_dock.dart `dockScrolledScale` there), and within this many pixels of the top is the top.
const double pillScrolledScale = 0.8;
const double pillTopSlack = 4;

/// The frame's state, public so pages can reach it ([AppShell.maybeOf], [live]): what is open in the pane and in the
/// list's place, and the ways to open and close them.
class AppShellState extends State<AppShell> with SingleTickerProviderStateMixin {
  /// The frame on the screen, for what has no context of its own to find it by (the API, lib/api/methods.dart).
  static AppShellState? live;

  /// The list's width as dragged, kept between runs (PaneWidth 'list'); null for the width it is made with.
  double? _dragged;

  /// A circle's members' width beside the chat as dragged, kept the same way (PaneWidth 'members'), one width for
  /// every circle; null for the width the aside is made with.
  double? _membersDragged;

  /// The thread's width in the aside where the person has dragged it (AppShell.threadWidthAt), kept as 'thread'.
  double? _threadDragged;

  /// The pill, sized as Ghost.md's dock is (Matt, 2026-11-15: "Make the dock slightly larger when scrolled to the top
  /// of the page and make it get smaller when we scroll down just like ghost markdown does match the sizes"): its
  /// whole size at the list's top, four fifths once the person scrolls it down, and whole again only when the list is
  /// back at its top, whoever took it there. A scroll the app makes (a jump back to where it was) leaves it as it is;
  /// so does one across the page or inside something in it. Shrinks in the kit's fast duration, grows in its normal
  /// one, both easing out; at once under reduced motion. On a computer, as Ghost.md's desktop dock, it rests at the
  /// smaller size. 0 whole, 1 small.
  late final AnimationController _small = AnimationController(vsync: this, value: Sms.computer ? 1 : 0);
  late final Animation<double> _pillScale = _small.drive(Tween<double>(begin: 1, end: pillScrolledScale));
  double _smallGoal = Sms.computer ? 1 : 0;

  /// Every scroll under the frame: the page's own list back at its top makes the pill whole, the person scrolling it
  /// down makes it small. Never claims the notification.
  bool _pillHeard(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final m = n.metrics;
    if (!m.hasPixels || m.pixels <= m.minScrollExtent + pillTopSlack) {
      _pillGo(0);
      return false;
    }
    final theirs = switch (n) {
      UserScrollNotification(:final direction) => direction != ScrollDirection.idle,
      ScrollStartNotification(:final dragDetails) => dragDetails != null,
      ScrollUpdateNotification(:final dragDetails) => dragDetails != null,
      _ => false,
    };
    if (theirs) _pillGo(1);
    return false;
  }

  /// Moves the pill towards whole (0) or small (1); always small on a computer.
  void _pillGo(double goal) {
    if (Sms.computer) goal = 1;
    if (_smallGoal == goal || !mounted) return;
    _smallGoal = goal;
    final t = context.tokens;
    if (t.reducedMotion) {
      _small.value = goal;
      return;
    }
    _small.animateTo(goal, duration: t.duration(goal == 1 ? 'glacier-duration-fast' : 'glacier-duration-normal'), curve: t.curve('glacier-ease-out'));
  }

  /// The frame's two navigators: the pane's pages, and what stands in the list's place.
  final _pane = GlobalKey<NavigatorState>();
  final _side = GlobalKey<NavigatorState>();

  /// Which page is open, for usage events (lib/analytics): the list's and the pane's Navigators are the frame's own,
  /// so the app's watch on its root Navigator never saw a conversation, a circle or Settings open (found 2026-11-30:
  /// every page on a phone was `_Home`). The pane with nothing in it is the list under it.
  final _sideWatch = AnalyticsWatch(layer: UsageLayer.list);
  final _paneWatch = AnalyticsWatch(layer: UsageLayer.pane);
  late final List<NavigatorObserver> _paneObservers = [...widget.paneObservers, _paneWatch, NavTold(_placeSoon)];
  late final List<NavigatorObserver> _sideObservers = [_sideWatch, NavTold(_placeSoon)];

  /// Where the window has been, for Back and Forward (lib/ui/nav_history.dart): the title strip's arrows, the keys
  /// (KeyCommand.back, KeyCommand.forward) and a mouse's side buttons.
  late final history = NavHistory(goBack: back, goForward: forward, toggleSide: toggleSide);

  /// The pane's page as [show] was given it, and the section it was said to be: what a step back to it opens again.
  Widget? _page;
  String? _section;

  /// A step is being made: the place the frame comes to rest on is the one stepped to, not a new one.
  bool _stepping = false;

  /// The place last seen, not yet written: it is written once the frame has shown it twice running, so what is passed
  /// through on the way somewhere (a circle's list before its first space opens beside it) is no place of its own.
  NavPlace? _seen;
  bool _placeDue = false;

  /// What is in the list's place and the pane now.
  NavPlace get _place => NavPlace(
        side: settingsOpen ? 'settings' : circleOpen && _circleSeed != null ? '${NavPlace.circlePrefix}$_circleSeed' : _archivedOpen ? 'archive' : 'messages',
        page: _open == null ? null : _page,
        thread: _open == null ? null : _thread,
        showing: _open == null ? null : _showing,
        section: _open == null ? null : _section,
        space: _open != null && _showing == 'circle' ? openCircleSpaceSeed.value : null,
      );

  /// The page on top of [nav], or null.
  static Route<dynamic>? _top(NavigatorState? nav) {
    Route<dynamic>? top;
    nav?.popUntil((r) {
      top ??= r;
      return true;
    });
    return top;
  }

  /// Whether something stands over the place shown: a page opened over the pane's (a conversation's details), or one
  /// over the list that is none of the frame's own.
  bool get _somethingOver {
    final open = _open;
    if (open != null && open.isActive && !open.isCurrent) return true;
    final top = _top(_side.currentState);
    return top != null && !top.isFirst && top != _archive && top != _settings && top != _circle;
  }

  /// A page came or went: the place is looked at once this frame is drawn.
  void _placeSoon() {
    if (_placeDue) return;
    _placeDue = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _placeDue = false;
      if (mounted) _placeLook();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _placeLook() {
    history.over = _somethingOver;
    final place = _place;
    final seen = _seen;
    if (seen == null || !seen.same(place)) {
      // New since the last look: written if it is still the place a frame on.
      _seen = place;
      _placeSoon();
      return;
    }
    _seen = place;
    if (_stepping) {
      _stepping = false;
      history.settle(place);
    } else {
      history.visit(place);
    }
  }

  /// Back: what is open over the place shown is closed, else the window goes to the place before this one. False
  /// where there is nothing to go back to.
  bool back() {
    if (_somethingOver) {
      final open = _open;
      final pane = open != null && open.isActive && !open.isCurrent;
      (pane ? _pane : _side).currentState?.maybePop();
      return true;
    }
    return _step(-1);
  }

  /// Forward: to the place Back was pressed on. False where there is none.
  bool forward() => !_somethingOver && _step(1);

  bool _step(int by) {
    // A place seen and not yet written is written first, so it is the one stepped from.
    if (!_stepping && _seen != null) history.visit(_place);
    while (true) {
      final to = history.step(by);
      if (to == null) return false;
      // A circle left since is nowhere to go: the next place is tried.
      final seed = to.circle;
      final circle = seed == null ? null : Circles.instance.bySeed(seed);
      if (seed != null && circle == null) {
        history.drop(by: by);
        continue;
      }
      _goTo(to, circle);
      return true;
    }
  }

  /// Makes the window [to] again: the list's place first, then the pane's page as it was opened.
  void _goTo(NavPlace to, Circle? circle) {
    _stepping = true;
    if (to.side != 'settings' && settingsOpen) closeSettings();
    switch (to.side) {
      case 'archive':
        // Under a circle opened over it, it is there already; else opened as its ring opens it.
        if (_archivedOpen && circleOpen) {
          _side.currentState?.popUntil((r) => r == _archive || r.isFirst);
        } else {
          go('archive');
        }
      case 'settings':
        _settingsList();
      case 'messages':
        home();
      default:
        if (circle != null && (_circleSeed != circle.seed || !circleOpen)) openCircle(circle, bare: true);
    }
    final page = to.page;
    if (page == null) {
      close();
    } else {
      if (to.space != null) openCircleSpaceSeed.value = to.space;
      show(page, thread: to.thread, showing: to.showing, section: to.section);
    }
    _placeSoon();
  }

  /// The page open in the pane, and the conversation it is where it is one. Null: nothing is open.
  PageRouteBuilder<void>? _open;
  int? _thread;

  /// Which of the pill's rings the pane's page is, where it is one: 'new', 'contacts' or 'settings'.
  String? _showing;

  /// The Archived list, while it is open in the list's place.
  Route<void>? _archive;
  bool get _archivedOpen => _archive != null;

  /// Settings' list of sections, while it is open in the list's place (Matt, 2026-11-14: "when the settings is open
  /// on desktop replace the normal sidebar so it's only a two pane layout not a three pane"): the page of the
  /// section chosen is the pane's, beside it in a wide window and over it on a phone.
  Route<void>? _settings;

  /// Whether Settings is open in the list's place.
  bool get settingsOpen => _settings != null;

  /// A circle, while it is open in the list's place, with a way back at its top (Matt, 2026-11-17: "make a new design
  /// for [circles] ... with it's own sidebar full of spaces"); its spaces open in the pane.
  Route<void>? _circle;
  bool get circleOpen => _circle != null;

  /// The seed of the circle open in the list's place, or null.
  String? get openCircleSeed => _circleSeed;

  /// What the pane shows, by the name it was shown with; null with nothing there.
  String? get paneShowing => _open == null ? null : _showing;

  /// The workspace open in the list's place ("slack:T0123"; lib/inbox/workspaces.dart), or null, and its page.
  String? get openWorkspaceKey => _workspaceKey;
  String? _workspaceKey;
  Route<void>? _workspace;
  String? _circleSeed;

  /// The circle whose members are in the aside at the window's end, by its seed; null with none there (Matt,
  /// 2026-11-29: "make sure the users list opens in an aside instead of a modal drawer").
  String? get circleMembersOpen => _membersOf;
  String? _membersOf;

  /// Opens [c]'s members in the aside, or puts the aside away where it is theirs already.
  void toggleCircleMembers(Circle c) => setState(() {
        _membersOf = _membersOf == c.seed ? null : c.seed;
        // The aside holds one thing: a thread there gives way.
        if (_membersOf != null) {
          _aside = null;
          _asideFor = null;
        }
      });

  /// Puts the members aside away.
  void closeCircleMembers() {
    if (_membersOf != null) setState(() => _membersOf = null);
  }

  /// What else is in the aside at the window's end, beside what the pane shows: a thread (lib/ui/thread_aside.dart;
  /// Matt, 2026-12-02: "make threads have an aside when clicking on them to view them"). One thing at a time is there:
  /// it takes the members' place and they take its. It belongs to the page the pane showed as it was opened
  /// ([_asideFor]) and goes with that page.
  ShellAside? _aside;
  Route<void>? _asideFor;

  /// The aside as it stands: null with none, or once the page it was opened beside has gone.
  ShellAside? get _asideNow => _aside != null && _open != null && identical(_asideFor, _open) ? _aside : null;

  /// What is in the aside by its [ShellAside.id]; null with nothing there.
  String? get asideOpen => _asideNow?.id;

  /// Puts [aside] in the aside at the window's end, in place of whatever is there. False, and nothing done, where the
  /// pane is empty: an aside is beside something, and whoever asked shows it some other way.
  bool openAside(ShellAside aside) {
    if (_open == null) return false;
    setState(() {
      _aside = aside;
      _asideFor = _open;
      _membersOf = null;
    });
    return true;
  }

  /// Puts the aside away: whatever is there, or only [id]'s. Safe to ask while the frame is being built (a page that
  /// opened one, going): it goes once the frame is drawn.
  void closeAside([String? id]) {
    bool there() => mounted && _aside != null && (id == null || _aside!.id == id);
    if (!there()) return;
    void put() {
      if (there()) {
        setState(() {
          _aside = null;
          _asideFor = null;
        });
      }
    }

    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => put());
    } else {
      put();
    }
  }

  /// The section of Settings whose page is in the pane, or null: the row Settings' list marks.
  final settingsSection = ValueNotifier<String?>(null);

  /// How many conversations are archived, as the list last counted them: said in the Archive ring's menu.
  final archived = ValueNotifier<int>(0);

  /// How many archived texts are unread, as the list last counted them ([countArchivedUnread]). The number on the
  /// Archive ring is these and the networks' archived chats that are unread ([_archiveBadge]): the count of what is
  /// in the archive never fell when it was read (GMFB-14, @kevin: "I have notifications showing on my archive but I
  /// have read all of the messages in the archive to try to clear it and nothing happens").
  final archivedUnread = ValueNotifier<int>(0);

  /// How many conversations in Messages are unread, as the list last counted them: the number on the Messages ring
  /// (GMFB-17, Matt, Android 0.12.3: "When messages have unreads the message bubble icon in the sidebar should show the
  /// count in a unread badge same with circles"). Texts, network chats and spaces' chats alike, as the list's own Mark
  /// all as read counts them, and only those Messages shows (a hidden kind's are not counted).
  final messagesUnread = ValueNotifier<int>(0);

  /// Counts the archived texts that are unread again; the list does as it loads, and so does marking them read.
  Future<void> countArchivedUnread() async {
    try {
      final page = await Sms.instance.conversationsPage(archived: true);
      archivedUnread.value = page.items.where((c) => c.unread).length;
    } catch (_) {}
  }

  /// The number on the Archive ring: archived conversations with something unread, texts and networks' alike.
  int get _archiveBadge => archivedUnread.value + Inbox.instance.ready.fold<int>(0, (n, net) => n + net.archivedChats.where((c) => c.unread > 0).length);

  /// The same number, for the Archived row at the foot of Messages, which is the way to the archive beside the rail
  /// (lib/ui/conversations.dart): the rail has no Archive ring.
  int get archiveUnread => _archiveBadge;

  /// Everything in the archive marked read, as the Archive ring's menu does: for the Archived row's menu beside the rail.
  Future<void> markArchiveRead() => _archiveRead();

  /// Whether the navigation as last drawn has an Archive ring, which wears the archive's unread count: the pills
  /// have, the rail has not (Matt, 2026-12-04: "remove archived from the navigation rail"). The rail's answer until
  /// the frame is first drawn, the rail being what a device that never chose has ([NavStyle.fallback]).
  bool _archiveRing = NavStyle.fallback != NavStyle.rail;

  /// The number for the Mac's dock icon: the numbers the navigation wears, added up, so that whatever the dock counts
  /// can be seen in the app. What is unread in Messages and in every circle, and what is unread in the archive only
  /// where an Archive ring says so ([_archiveRing]).
  ///
  /// Beside the rail the archive was counted too, though nothing there shows it but the Archived row under the last
  /// conversation of Messages: two archived texts nobody had read stood on the dock with Messages and every circle
  /// read, and Mark all read, which is Messages' own, could not clear them (Matt, 2026-12-07: "all is marked as read
  /// but i still see two notifications"). An archived conversation is put away: it makes no notification and no sound
  /// either (lib/desktop/remote.dart, lib/inbox/alerts.dart), and its row still says how many of them are unread.
  ///
  /// And the friend requests that wait for an answer, which the Contacts ring wears ([Buddies.waiting]; Matt,
  /// 2026-12-10: "New friend requests don't update notification badge on the dock icon or on the contacts / friends
  /// page button").
  @visibleForTesting
  int get dockCount =>
      messagesUnread.value + (_archiveRing ? _archiveBadge : 0) + Circles.instance.all.fold<int>(0, (n, c) => n + Circles.instance.unread(c)) + Buddies.instance.waiting;

  /// The Mac's dock icon badge ([dockCount]). Sent only when the number changes: what it listens to (calls among
  /// them) tells of far more than unread counts.
  void _updateBadge() {
    if (!PlatformInfo.isMacOS) return;
    final n = dockCount;
    if (n == _badgeShown) return;
    _badgeShown = n;
    unawaited(MacPlatform.setBadge(n));
  }

  /// The number last put on the dock icon; null before the first.
  int? _badgeShown;

  bool _wide = false;

  /// Whether a circle's members stand beside the chat as the window is now ([AppShell.membersBesideAt]); set as the
  /// frame is built.
  bool _membersBeside = false;

  /// Whether Android's back has something to close in the pane, and something to go back from in the list.
  bool _paneBack = false;
  bool _sideBack = false;

  /// Told each time the pane's page closes or gives way to another: the list reads its conversations again, as it
  /// did on a phone whenever a conversation was come back from.
  final closed = ValueNotifier<int>(0);

  /// The conversation open in the pane, or null.
  int? get thread => _thread;

  /// Whether the list and the pane are side by side.
  bool get wide => _wide;

  /// The hangout whose call this device is in, as last drawn: the list's place and the pill's change with it.
  String? _inHangout;

  /// The pane shows the space whose call this device is in (a circle's space opened beside its list).
  bool get _paneShowsCall {
    final s = Voice.instance.session;
    return s != null && s.channel.hangout && _showing == 'circle' && openCircleSpaceSeed.value == s.channel.seed;
  }

  /// Draws the frame again when this device comes into or leaves a hangout's call, and for nothing else of a call's.
  void _voiceChanged() {
    final s = Voice.instance.session;
    final now = s != null && s.channel.hangout ? s.channel.room : null;
    if (now != _inHangout && mounted) setState(() => _inHangout = now);
  }

  @override
  void initState() {
    super.initState();
    live = this;
    // Asked here, over the app's pages, before a circle's only relay up is reached straight from this device
    // (lib/net/circle_fallback.dart).
    CircleFallback.instance.confirm = (host) async => mounted && await askCircleRelayDirect(context, host);
    // Told once this frame is drawn: the title strip, which listens, is being built with it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) NavHistory.live.value = history;
    });
    // The keyboard's commands and push to talk, heard on every page (lib/keys.dart).
    HardwareKeyboard.instance.addHandler(_key);
    Voice.instance.addListener(_voiceChanged);
    FriendCalls.instance.ended.addListener(_callEnded);
    _ringActions = Sms.instance.ringAction.stream.listen(_ringAction);
    Circles.instance.removedFrom.addListener(_removed);
    _joins = Circles.instance.joined.listen(_someoneJoined);
    Circles.instance.addListener(_landIfReady);
    // A circle came into a blend this device may manage: said, since nothing else told the host's admins it had (Matt,
    // 2026-11-29; lib/circles/blends.dart onCame).
    Circles.instance.blends.onCame = (seed, circle, space) {
      if (mounted) toast(context, '{circle} joined {blend}'.tf({'circle': circle, 'blend': space}));
    };
    // A circle's link held while the app was being set up, or copied by the invite page before the app was got
    // (lib/circles/pending_link.dart): the circle joined and opened, now there is a list to open it in.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_takeHeldLink()));
    // Someone with no username is asked to pick one, in a drawer (lib/ui/username_prompt.dart).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) maybePromptUsername(context);
    });
    // And someone's add-me link that started the app on a computer or an iPhone before the frame was up (GMFB-34,
    // lib/desktop/links.dart): asked about now.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final add = DeskLinks.takeHeldAdd();
      if (add != null && mounted) askToAdd(context, add);
    });
    // What's new, once after an update (Matt, 2026-11-19: "Implement a changelog that pops up ever time a new update is
    // released with release notes"): a moment after the frame is up, over it.
    // Then a cosmetic pack given to this person, once (lib/ui/pack_gift.dart; Matt, 2026-11-30: the Alpha pack for the
    // alpha testers), and again whenever the badges that give one arrive later from the relay.
    Future<void>.delayed(const Duration(milliseconds: 600), () async {
      if (!mounted) return;
      // Not over the recovery words just after signing up, which the app opens under: once they close.
      await MacChrome.afterOnboarding();
      if (!mounted) return;
      await showWhatsNewIfUpdated(context);
      // Then how Stardust is earned, once (lib/ui/stardust_guide.dart; Matt, 2026-12-08: "Add a popup for users to walk
      // them through the referral program").
      if (mounted) await showStardustGuideIfDue(context);
      _packsReady = true;
      _packGifts();
    });
    Me.instance.addListener(_packGifts);
    // The circles' invite words this device may change, claimed again so the relay keeps them (it lets one go a year
    // after it was last set; lib/circles/invite_word.dart): once the hub is likely reached.
    _renewWords = Timer(const Duration(seconds: 30), () {
      if (mounted) unawaited(Circles.instance.renewInviteWords());
    });
    // The Marketplace's catalog (the plugins from other developers in Settings › Plugins), withdrawals and a developer's
    // own submissions, read a little after starting and every few hours (lib/market/market_state.dart): never under a
    // test, never on an iPhone, which has no store packs.
    if (!PlatformInfo.environment.containsKey('FLUTTER_TEST') && InstalledPlugins.instance.storeAllowed) unawaited(MarketState.instance.start());
    // What the packs and the Marketplace have to say as it happens: a pack withdrawn (with the way to its page), paused,
    // loaded from the API, and a developer's decisions.
    _notices = [InstalledPlugins.instance.notices.listen(_notice), MarketState.instance.notices.listen(_notice)];
    // The name watch's word on this person's own username, the moment it comes (lib/net/name_watch.dart): the relay gave
    // it to another key, by its own answer or as a friend's app saw.
    _names = NameWatch.notices.listen(_nameNotice);
    // The Mac's dock icon badge: kept up with the same things the navigation's counts listen to.
    if (PlatformInfo.isMacOS) {
      _badgeListenable = Listenable.merge([Voice.instance, Circles.instance, Buddies.instance, Inbox.instance.changes, messagesUnread, archivedUnread]);
      _badgeListenable!.addListener(_updateBadge);
      _updateBadge();
    }
  }

  Listenable? _badgeListenable;

  StreamSubscription<NameChange>? _names;

  void _nameNotice(NameChange c) {
    if (!mounted) return;
    final by = c.by;
    // Said once, calmly: the usual reasons are ordinary ones, and the words name them.
    toast(context, nameNoticeWords(c, who: by == null ? null : (Buddies.instance.byId(by)?.shown ?? 'A friend')));
  }

  List<StreamSubscription<PackNotice>> _notices = const [];

  /// The key push to talk is held on, while it is: its letting go turns the microphone off again.
  LogicalKeyboardKey? _talking;

  /// A key pressed anywhere in the app: a command of lib/keys.dart, or push to talk. True where it was one, so the
  /// page under it does not also take it. Not while Settings is waiting for keys to put a command on.
  bool _key(KeyEvent e) {
    // The quick switcher open: its field and its list have the keys.
    if (!mounted || KeyRecorder.listening || _switcher) return false;
    final keys = Keys.instance;
    final session = Voice.instance.session;
    // Letting go of push to talk: off again.
    if (e is KeyUpEvent && _talking != null && e.logicalKey == _talking) {
      _talking = null;
      if (session != null && keys.pushToTalk) {
        session.setMuted(true, quiet: true);
        Sounds.instance.play(UiSound.pushToTalkOff);
      }
      return true;
    }
    // The app locked (lib/app_lock, GMFB-46): no command starts behind the lock screen, whose number pad has the keys.
    // (Push to talk let go of, above, still turns the microphone off.)
    if (AppLock.instance.locked) return false;
    if (e is! KeyDownEvent) return e is KeyRepeatEvent && _talking != null && e.logicalKey == _talking;
    final command = keys.commandFor(e, typing: Keys.typing);
    if (command == null) return false;
    switch (command) {
      case KeyCommand.pushToTalk:
        // Only in a call, with push to talk on: otherwise the key is the key.
        if (session == null || !keys.pushToTalk || session.locked) return false;
        _talking = e.logicalKey;
        session.setMuted(false, quiet: true);
        Sounds.instance.play(UiSound.pushToTalkOn);
      case KeyCommand.toggleMute:
        if (session == null) return false;
        session.setMuted(!session.muted);
      case KeyCommand.toggleDeafen:
        if (session == null) return false;
        session.setDeafened(!session.deafened);
      case KeyCommand.leaveCall:
        if (session == null) return false;
        unawaited(Voice.instance.leave());
      case KeyCommand.miniWindow:
        // In a call (or back out of the mini window, the call still on): lib/ui/call_mini.dart.
        if (session == null || !CallMini.here) return false;
        unawaited(toggleCallMini(context));
      case KeyCommand.newChat:
        go('new');
      case KeyCommand.search:
        go('messages');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (Keys.searchFocus.context != null) Keys.searchFocus.requestFocus();
        });
      case KeyCommand.messages:
        go('messages');
      case KeyCommand.contacts:
        go('contacts');
      case KeyCommand.archive:
        go('archive');
      case KeyCommand.voice:
        go('voice');
      case KeyCommand.settings:
        settings();
      case KeyCommand.plugins:
        settings('plugins');
      case KeyCommand.closePage:
        if (settingsOpen) {
          closeSettings();
        } else {
          close();
        }
      case KeyCommand.shortcuts:
        settings('shortcuts');
      case KeyCommand.back:
        return back();
      case KeyCommand.forward:
        return forward();
      case KeyCommand.toggleSidebar:
        return toggleSide();
      case KeyCommand.quickSwitch:
        quickSwitch();
      case KeyCommand.nextChat:
        return stepConversation(1);
      case KeyCommand.previousChat:
        return stepConversation(-1);
      case KeyCommand.markRead:
        final list = ConversationsScreen.live;
        if (list == null) return false;
        unawaited(list.markShownRead());
      case KeyCommand.bold:
      case KeyCommand.italic:
      case KeyCommand.code:
      case KeyCommand.strike:
      case KeyCommand.spoiler:
      case KeyCommand.quote:
        return Keys.format(command);
    }
    return true;
  }

  /// The list put away beside a conversation (KeyCommand.toggleSidebar), the pane the whole window; back with the same
  /// keys. Only on a wide window.
  bool _sideHidden = false;

  /// Puts the list away or brings it back (KeyCommand.toggleSidebar, the title strip's toggle). Only where the list
  /// stands beside the pane with something open in it: on a phone the list is the page. False where it did nothing.
  bool toggleSide() {
    if (!_wide || _open == null || _showing == 'wallet') return false;
    setState(() => _sideHidden = !_sideHidden);
    return true;
  }

  /// The quick switcher is up (KeyCommand.quickSwitch).
  bool _switcher = false;

  /// Opens the quick switcher: every conversation by name, and the app's places (GMFB-41).
  void quickSwitch() => setState(() => _switcher = true);

  /// Opens the conversation [by] rows below the one open (above, where negative) in the list as it is shown: the first
  /// or the last where none of the list's is open. False where there is no list or nothing in it.
  bool stepConversation(int by) {
    final list = ConversationsScreen.live;
    final order = list?.order ?? const <Conversation>[];
    if (list == null || order.isEmpty) return false;
    final at = order.indexWhere((c) => c.id == thread);
    final next = Keys.stepTo(order.length, at, by);
    if (next == at) return true;
    list.openConversation(order[next]);
    return true;
  }

  /// The places the quick switcher offers beside the conversations, with the keys each is on.
  static const _places = [
    ('new', 'Start something new', KeyCommand.newChat),
    ('messages', 'Messages', KeyCommand.messages),
    ('contacts', 'Contacts', KeyCommand.contacts),
    ('archive', 'Archive', KeyCommand.archive),
    ('voice', 'Spaces', KeyCommand.voice),
    ('settings', 'Settings', KeyCommand.settings),
    ('plugins', 'Plugins', KeyCommand.plugins),
    ('shortcuts', 'Keyboard shortcuts', KeyCommand.shortcuts),
  ];

  /// The most conversations the switcher lists: the newest, which are the ones jumped to.
  static const _switchMost = 400;

  /// What the quick switcher lists: the newest conversations ('c:<id>'), then the places to go to ('go:<place>').
  List<CommandDescriptor> _switchCommands() {
    final every = ConversationsScreen.live?.every ?? const <Conversation>[];
    return [
      for (final c in every.take(_switchMost))
        CommandDescriptor(
          id: 'c:${c.id}',
          label: c.title,
          group: 'Conversations',
          keywords: [for (final p in c.people) p.address].join(' '),
          detail: c.unread ? 'Unread' : null,
        ),
      // Only the places this device has (Keys.offered): no Plugins in a browser.
      for (final (id, label, command) in _places)
        if (Keys.offered(command)) CommandDescriptor(id: 'go:$id', label: label, group: 'Go to', shortcut: Keys.instance.of(command)?.label),
    ];
  }

  /// Opens what was chosen in the switcher, by the id [_switchCommands] gave it.
  void _runSwitch(String id) {
    if (id.startsWith('c:')) {
      final want = int.tryParse(id.substring(2));
      final list = ConversationsScreen.live;
      final c = list?.every.where((c) => c.id == want).firstOrNull;
      if (list != null && c != null) list.openConversation(c);
      return;
    }
    switch (id.substring(3)) {
      case 'settings':
        settings();
      case 'shortcuts':
        settings('shortcuts');
      case 'plugins':
        settings('plugins');
      case final place:
        go(place);
    }
  }

  void _notice(PackNotice n) {
    if (!mounted) return;
    if (n.kind == 'withdrawn') {
      toast(context, n.words, action: GlacierToastAction(label: 'See it', onPress: () => plugins(plugin: registryIdOf(n.packId))));
      return;
    }
    toast(context, n.words);
  }

  /// Put out of a circle by its owner or an admin (Circles.removeMember): said, since the circle just goes.
  void _removed() {
    final name = Circles.instance.removedFrom.value;
    if (name == null || !mounted) return;
    Circles.instance.removedFrom.value = null;
    toast(context, 'You were removed from $name');
  }

  StreamSubscription<CircleJoin>? _joins;

  /// The circles' invite words claimed again a little after starting (initState).
  Timer? _renewWords;

  /// Someone new in one of this device's circles, while the app is in front: said, with the way to the circle (Matt,
  /// 2026-11-19: "add join notifications for memebers in circles"). A phone in the background notifies instead
  /// (lib/main.dart). Not while that circle is the one open, whose members list has them already.
  void _someoneJoined(CircleJoin j) {
    if (!mounted || !AppState.of(context).flag('notif_joins')) return;
    if (WidgetsBinding.instance.lifecycleState case final s? when s != AppLifecycleState.resumed) return;
    if (openCircleSeed == j.circle.seed) {
      toast(context, j.line);
      return;
    }
    toast(context, j.line, action: GlacierToastAction(label: 'Open', onPress: () {
      final c = Circles.instance.bySeed(j.circle.seed);
      if (c != null && mounted) openCircle(c);
    }));
  }

  /// Joins and opens the circle whose link was held from before the frame was up (lib/circles/pending_link.dart).
  Future<void> _takeHeldLink() async {
    final link = await PendingCircleLink.take(fresh: Circles.instance.all.isEmpty);
    if (link == null || !mounted) return;
    // A blend's invite held: which circle to bring in is asked, and it waits under Circles where there is none yet.
    if (BlendInvite.isIn(link)) {
      openBlendInvite(context, link);
      return;
    }
    // On another relay than this app's: said, not joined (GMFB-25).
    final away = circleLinkElsewhere(link);
    if (away != null) return toast(context, away, tone: GlacierToastTone.danger);
    final c = Circles.instance.joinLink(link);
    if (c == null || !mounted) return;
    openCircle(c, land: true);
    toast(context, 'You joined ${c.name}');
  }

  StreamSubscription<String>? _ringActions;

  /// Answer or Decline on a friend's call's notification (android IncomingCall.kt, GMFB-28).
  Future<void> _ringAction(String what) async {
    final v = Voice.instance;
    final r = v.ringing;
    if (r == null || r.call == null) return;
    if (what == 'decline') return v.dismissRing();
    try {
      await v.join(r.channel, video: r.video);
      if (mounted) go('voice');
    } catch (e) {
      if (mounted) toast(context, 'Couldn\'t answer: $e', tone: GlacierToastTone.danger);
    }
  }

  /// A call to a friend that ended unanswered (GMFB-28): said, as a phone says it.
  void _callEnded() {
    final why = FriendCalls.instance.ended.value;
    if (why == null || !mounted) return;
    FriendCalls.instance.ended.value = null;
    toast(context, why);
  }

  @override
  void dispose() {
    Me.instance.removeListener(_packGifts);
    FriendCalls.instance.ended.removeListener(_callEnded);
    _ringActions?.cancel();
    unawaited(_names?.cancel());
    HardwareKeyboard.instance.removeHandler(_key);
    if (identical(live, this)) live = null;
    // After the frame, as above: nothing may be told to build again while the frame is being taken down.
    final was = history;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (identical(NavHistory.live.value, was)) NavHistory.live.value = null;
    });
    Voice.instance.removeListener(_voiceChanged);
    Circles.instance.removedFrom.removeListener(_removed);
    Circles.instance.removeListener(_landIfReady);
    unawaited(_joins?.cancel());
    for (final sub in _notices) {
      unawaited(sub.cancel());
    }
    _renewWords?.cancel();
    _small.dispose();
    closed.dispose();
    archived.dispose();
    _badgeListenable?.removeListener(_updateBadge);
    if (PlatformInfo.isMacOS) unawaited(MacPlatform.setBadge(0));
    archivedUnread.dispose();
    messagesUnread.dispose();
    settingsSection.dispose();
    super.dispose();
  }

  /// The pane's route for [page], arriving as [_arrive] says.
  /// Over the list it can be swiped back off it (lib/ui/swipe_back.dart).
  PageRouteBuilder<void> _route(Widget page) => SwipeBackRoute<void>(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, _, _) => _PanePage(child: page),
        transitionsBuilder: _arrive,
        swipeable: _overList,
      );

  /// Whether a page is over the list, where a finger can pull it off (SwipeBackRoute), rather than beside it.
  static bool _overList(BuildContext context) => !AppShell.wideOf(context);

  /// [a] on its curves as a page comes and goes; straight while a finger is pulling it, so it stays under the finger,
  /// and on until it settles (SwipeBackRoute.swiping).
  static Animation<double> _slid(BuildContext context, Animation<double> a) {
    final route = ModalRoute.of(context);
    if (route is SwipeBackRoute && route.swiping) return a;
    return CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
  }

  /// A page slid in from the window's end, as a phone's pages are.
  static Widget _slide(BuildContext context, Animation<double> a, Animation<double> _, Widget child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(_slid(context, a)),
        child: child,
      );

  /// How a page arrives. Beside the list a page takes the place of the last one, so it fades in; over the list it
  /// slides across it, as a phone's pages do.
  static Widget _arrive(BuildContext context, Animation<double> a, Animation<double> b, Widget child) => AppShell.wideOf(context)
      ? FadeTransition(opacity: CurvedAnimation(parent: a, curve: const Interval(0, 0.55)), child: child)
      : _slide(context, a, b, child);

  /// Opens [page] in the pane, in place of whatever was there. [thread] is the conversation it is, for the list to
  /// mark; [showing] is the pill's ring it is ('new', 'contacts', 'settings'), for the pill to fill; [section] is
  /// the section of Settings it is, for Settings' list to mark.
  /// Whether what's new has been shown (or wasn't due), so a pack's gift never opens over it.
  bool _packsReady = false;

  /// Says a cosmetic pack this person has and hasn't been told of: Customize opens Profile, where Look puts it on.
  void _packGifts() {
    if (!mounted || !_packsReady) return;
    unawaited(showPackGiftsIfDue(context, customize: () => openProfileEditor(context)));
  }

  void show(Widget page, {int? thread, String? showing, String? section}) {
    final nav = _pane.currentState;
    if (nav == null) {
      // Asked for before the first frame (a notification that opened the app): once there is a pane.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pane.currentState != null) show(page, thread: thread, showing: showing, section: section);
      });
      return;
    }
    final route = _route(page);
    final had = _open != null;
    setState(() {
      _open = route;
      _thread = thread;
      _showing = showing;
      _page = page;
      _section = section;
      // What was beside the page before goes with it.
      _aside = null;
      _asideFor = null;
    });
    settingsSection.value = showing == 'settings' ? section : null;
    AppShell.paneShown.value = showing;
    // Anything but a page of Settings puts Settings' list away: a conversation, a new chat and the contacts are
    // kept with the conversations.
    if (showing != 'settings' && settingsOpen) home();
    nav.pushAndRemoveUntil(route, (r) => r.isFirst);
    // The list under a page that covers it is not drawn, and is drawn again as the page starts to leave.
    route.animation?.addStatusListener((_) {
      if (mounted && _open == route) setState(() {});
    });
    route.popped.then((_) {
      if (!mounted || _open != route) return;
      setState(() {
        _open = null;
        _thread = null;
        _showing = null;
        _page = null;
        _section = null;
        _sideHidden = false;
        _aside = null;
        _asideFor = null;
      });
      settingsSection.value = null;
      AppShell.paneShown.value = null;
      closed.value++;
    });
    if (had) closed.value++;
  }

  /// Opens a conversation. One already open is left as it is, with whatever is half written in it.
  void openThread(int thread, List<Person> people, {String? draft}) {
    if (_thread == thread && _open != null && _open!.isCurrent && draft == null) return;
    show(conversationPage(key: ValueKey('thread-$thread-${draft == null ? '' : draft.hashCode}'), thread: thread, people: people, draft: draft), thread: thread);
  }

  /// Opens the new-message page, [body] already written where another app sent some words to text.
  void compose({String? body}) => show(ComposeScreen(key: UniqueKey(), body: body), showing: 'new');

  /// Takes Settings away, back to whatever it was opened over (the conversations, or a circle), its page going with it
  /// (Matt, 2026-11-18: "add a back arrow to the settings page"; Settings' back arrow beside its page).
  void closeSettings() {
    final route = _settings;
    if (route == null) return;
    final side = _side.currentState;
    if (side != null && route.isActive) side.removeRoute(route);
    // removeRoute does not complete [route.popped] the way a pop does: Settings' page is put away here instead.
    if (_settings == route) setState(() => _settings = null);
    if (_showing == 'settings') close();
  }

  /// Opens Settings, or the one [section] of it ([seek]: a setting on that section's page to scroll to). Settings'
  /// list of sections takes the list's place, and the section's page is the pane's: beside the list in a wide
  /// window, where the first section is opened if none is named, and over it on a phone.
  void settings([String? section, String? seek]) {
    // A plugin's own section (`ui.openSettings('plugin-spam')`, an old link, a search's hit on it), or a plugin or one
    // of its settings found on Plugins' (Settings' search reads every plugin's switch and cards there): Discover in
    // Plugins, at that plugin's page with the setting lit, as the Marketplace opened them.
    if (section?.startsWith('plugin-') ?? false) return plugins(plugin: section!.substring('plugin-'.length), seek: seek);
    if (section == 'plugins' && seek != null) return plugins(seek: seek);
    final side = _side.currentState;
    if (side == null) {
      // Asked for before the first frame: once there is a list.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _side.currentState != null) settings(section, seek);
      });
      return;
    }
    _settingsList();
    // Beside the list there is always a section's page: the first listed, where none is named and none is open, but
    // not Plugins at the list's head (settingsFirst).
    if (section == null && _wide && settingsSection.value == null) section = settingsFirst(settingsSections.where((s) => s.when == null))?.id;
    if (section != null) {
      show(SettingsSectionScreen(section, key: ValueKey('settings-$section-${seek ?? ''}'), seek: seek), showing: 'settings', section: section);
    } else if (!_wide && _showing == 'settings') {
      // On a phone, Settings asked for from one of its pages is its list.
      close();
    }
  }

  /// Puts Settings' list of sections in the list's place, where it is not there already; its page is [settings]'s
  /// to open, or a step back's ([_goTo]).
  void _settingsList() {
    final side = _side.currentState;
    if (side == null || settingsOpen) return;
    final route = SwipeBackRoute<void>(
      swipeable: _overList,
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, _, _) => const SettingsScreen(key: ValueKey('settings')),
      transitionsBuilder: _arrive,
    );
    setState(() => _settings = route);
    side.push(route);
    route.popped.then((_) {
      if (!mounted || _settings != route) return;
      setState(() => _settings = null);
      // Its page goes with it.
      if (_showing == 'settings') close();
    });
  }

  /// Opens [circle] in the list's place, with a way back at its top (lib/ui/circles/circle_screen.dart); beside it in
  /// a wide window its first space is opened, as Settings opens its first section. Its spaces open in the pane
  /// (`showing: 'circle'`), and go with it when it is left.
  /// Opens [c]'s chat where it is listed: a circle's space in its circle, a space of one's own in the Voice page (a
  /// mention's notification; Matt, 2026-11-19: "Add mentions support to spaces and circles with the @user prefix").
  void openSpace(VoiceChannel c) {
    final circle = Circles.instance.circleOf(c);
    if (circle != null) {
      openCircleSpaceSeed.value = c.seed;
      if (_circleSeed != circle.seed) openCircle(circle);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _side.currentContext;
        if (mounted && ctx != null) openCircleSpace(ctx, c);
      });
      return;
    }
    Voice.instance.view(c);
    go('voice');
  }

  ///
  /// [land]: just joined, so it opens on its welcome space (Matt, 2026-11-20: "allow setting a "welcome" channel";
  /// lib/circles/welcome.dart), on a phone as well, as soon as its manifest says which that is (a link's circle has only
  /// its name until then).
  ///
  /// [bare]: its list alone, with no space opened beside it: a step back or forward opens the page that was there.
  void openCircle(Circle circle, {bool land = false, bool bare = false}) {
    final side = _side.currentState;
    if (side == null) {
      // Asked for before the first frame: once there is a list.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _side.currentState != null) openCircle(circle, land: land, bare: bare);
      });
      return;
    }
    _landing = land ? (seed: circle.seed, until: DateTime.now().add(const Duration(minutes: 2))) : null;
    if (_showing != null) close();
    // From one circle to another, and beside the pane on a computer, its list is there at once (Matt, 2026-11-25:
    // "show the sidebar immediately as it animates in from the right and briefly shows the main chat sidebar when
    // switching between spaces"): the circle left slid away as the next slid in, with the conversations seen between
    // them. A phone coming from its conversations keeps the slide, as its other pages have.
    final atOnce = _wide || _circle != null;
    side.popUntil((r) => r.isFirst);
    final route = SwipeBackRoute<void>(
      swipeable: _overList,
      transitionDuration: atOnce ? Duration.zero : const Duration(milliseconds: 200),
      reverseTransitionDuration: _wide ? Duration.zero : const Duration(milliseconds: 160),
      pageBuilder: (context, _, _) => CircleScreen(key: ValueKey('circle-${circle.seed}'), seed: circle.seed),
      transitionsBuilder: _slide,
    );
    setState(() {
      _circle = route;
      _circleSeed = circle.seed;
      // Its members beside it from the start on a computer (GMFB-125, tintin: "should open members tab by default when
      // you open circle"; Matt: "Open on computers"); put away as ever with the members button. A phone keeps them
      // behind that button, where they would cover the list.
      if (_membersBeside) {
        _membersOf = circle.seed;
        _aside = null;
        _asideFor = null;
      }
    });
    side.push(route);
    route.popped.then((_) {
      if (!mounted || _circle != route) return;
      setState(() {
        _circle = null;
        _circleSeed = null;
        // Its members go with it.
        _membersOf = null;
      });
      // Its spaces go with it, and its settings or a new space of it open in the pane.
      if (_circlePage) close();
    });
    if (land && _landIfReady()) return;
    if (_wide && !bare) {
      // Its welcome space where it has one, else its first.
      final first = Circles.instance.landingOf(Circles.instance.bySeed(circle.seed) ?? circle) ?? circle.channels.firstOrNull;
      if (first != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _side.currentContext;
          if (mounted && _circle == route && ctx != null) openCircleSpace(ctx, first);
        });
      }
    }
  }

  /// Opens a network's workspace in the list's place, laid out as a circle is (lib/ui/workspace/workspace_screen.dart;
  /// Matt, 2026-12-08), with its first channel beside it on a computer.
  void openWorkspace(InboxNetwork network, InboxWorkspace ws) {
    final side = _side.currentState;
    if (side == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _side.currentState != null) openWorkspace(network, ws);
      });
      return;
    }
    if (_showing != null && !(_showing!.startsWith('inbox:${network.id}:') || _showing!.startsWith('workspace:'))) close();
    final atOnce = _wide || _circle != null || _workspace != null;
    side.popUntil((r) => r.isFirst);
    final route = SwipeBackRoute<void>(
      swipeable: _overList,
      transitionDuration: atOnce ? Duration.zero : const Duration(milliseconds: 200),
      reverseTransitionDuration: _wide ? Duration.zero : const Duration(milliseconds: 160),
      pageBuilder: (context, _, _) => WorkspaceScreen(key: ValueKey('workspace-${ws.key}'), network: network, workspace: ws.id, onBack: _wide ? null : () => _side.currentState?.maybePop()),
      transitionsBuilder: _slide,
    );
    setState(() {
      _workspace = route;
      _workspaceKey = ws.key;
    });
    side.push(route);
    route.popped.then((_) {
      if (!mounted || _workspace != route) return;
      setState(() {
        _workspace = null;
        _workspaceKey = null;
      });
    });
    if (_wide) {
      // Its first channel with something unread, else its first channel by name.
      final w = workspacesOf(network);
      final chats = [for (final c in network.shownChats) if (w?.workspaceOf(c.id)?.id == ws.id) c];
      final channel = chats.where((c) => c.unread > 0).firstOrNull ??
          (chats.where((c) => w?.kindOf(c.id) == WorkspaceChatKind.channel).toList()..sort((a, b) => a.title.compareTo(b.title))).firstOrNull;
      if (channel != null && !(_showing ?? '').startsWith('inbox:${network.id}:')) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _side.currentContext;
          if (mounted && _workspace == route && ctx != null) openWorkspaceChat(ctx, network, channel.id, title: channel.title);
        });
      }
    }
  }

  /// Takes the workspace [key] out of the list's place, where it is open (signed out of).
  void closeWorkspace(String key) {
    if (_workspaceKey != key) return;
    _side.currentState?.popUntil((r) => r.isFirst);
    if ((_showing ?? '').startsWith('inbox:') || (_showing ?? '').startsWith('workspace:')) close();
  }

  /// A workspace pressed in the rail: opened in the list's place, or, already open, its page back in front.
  void _railWorkspace(RailWorkspace w) {
    if (_workspaceKey == w.workspace.key && _workspace != null) {
      _side.currentState?.popUntil((r) => r == _workspace || r.isFirst);
      return;
    }
    if (_loosePage) close();
    openWorkspace(w.network, w.workspace);
  }

  /// A circle just joined, to be opened on its welcome space once its manifest names one, for a little while.
  ({String seed, DateTime until})? _landing;

  /// Opens the circle just joined on its welcome space, where its manifest names one now; true where it did.
  bool _landIfReady() {
    final l = _landing;
    if (l == null || !mounted) return false;
    final c = Circles.instance.bySeed(l.seed);
    if (c == null || _circleSeed != l.seed || DateTime.now().isAfter(l.until)) {
      _landing = null;
      return false;
    }
    final to = Circles.instance.landingOf(c);
    if (to == null) return false;
    _landing = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _side.currentContext;
      if (mounted && _circleSeed == c.seed && ctx != null) openCircleSpace(ctx, to);
    });
    return true;
  }

  /// What is open in the pane is the circle's own: one of its spaces, its settings, or a new space of it.
  bool get _circlePage => _showing == 'circle' || _showing == CircleDock.settings || _showing == CircleDock.newSpace;

  /// A space is open in the pane on its own, not as a circle's: the Voice page, which a space from the list opens in,
  /// or a Files space's files.
  bool get _loosePage => _showing == 'voice' || (_showing?.startsWith('files:') ?? false);

  /// Back to the main layout: the circle in the list's place is closed, with whatever of it is open in the pane, and
  /// the list is the conversations again (Home on the circle's dock).
  void leaveCircle() {
    if (_circlePage) close();
    home();
  }

  /// A ring of the app's own dock. From inside a circle, or with a space open on its own, the circle and the space are
  /// put away first, so every place the dock goes to is the main layout's (Matt, 2026-11-17: "when we're inside a
  /// space navigating to archive, contacts, settings, new, chat should take us back to the main home layout"). Only
  /// the dock's presses: a press inside a circle's space that asks for the call ([go] 'voice') leaves the circle
  /// where it is.
  void _dockGo(String id) {
    if (circleOpen || _circlePage) leaveCircle();
    if (id == 'messages') return goHome();
    if (_loosePage) close();
    go(id);
  }

  /// Home, from anywhere: the conversations in the list's place, with Settings, the Archive, a circle and whatever page
  /// was open in the pane (a conversation too) put away, as the app opens.
  void goHome() {
    if (circleOpen || _circlePage) leaveCircle();
    if (settingsOpen) closeSettings();
    close();
    go('messages');
  }

  /// A ring of the circle's dock ([CircleDock.items]), for the circle open in the list's place.
  void _circleGo(String id) {
    final c = _circleSeed == null ? null : Circles.instance.bySeed(_circleSeed!);
    final side = _side.currentState;
    if (id == CircleDock.home) return goHome();
    if (c == null || side == null) return leaveCircle();
    // Opened from inside the frame, so what opens finds the shell (a text's invite goes to a new chat here).
    final inside = _side.currentContext ?? context;
    switch (id) {
      case CircleDock.spaces:
        // The circle's list, with anything opened over it in the list's place taken away. Beside it the pane shows
        // a space again, the one last open there (else its first); on a phone the list is the screen.
        side.popUntil((r) => r == _circle || r.isFirst);
        if (_showing == 'circle') return;
        if (!_wide) {
          if (_open != null) close();
          return;
        }
        final last = c.channels.where((ch) => ch.seed == openCircleSpaceSeed.value).firstOrNull ?? c.channels.firstOrNull;
        if (last != null) {
          openCircleSpace(inside, last);
        } else if (_open != null) {
          close();
        }
      case CircleDock.members:
        toggleCircleMembers(c);
      case CircleDock.invite:
        // As the circle's roles say (lib/circles: CirclePerm.invite).
        if (!Circles.instance.can(c, CirclePerm.invite)) {
          toast(inside, 'Your role in ${c.name} can\'t invite people.');
        } else {
          unawaited(showCircleInvite(inside, c));
        }
      case CircleDock.newSpace:
        openCircleNewSpace(inside, c);
      case CircleDock.settings:
        // The app's own Settings, as the dock's cog is everywhere else (Matt, 2026-11-18: "make the settings button in
        // circles dock open the global app settings"); a circle's are under its name at the top of the sidebar.
        settings();
    }
  }

  /// The section in the pane is no longer one of Settings' (a plugin's page, and the plugin was switched off): the
  /// page goes, and beside the list the first section takes its place (Settings' list sees to that).
  void settingsGone() {
    if (_showing == 'settings') close();
  }

  /// Opens Settings › Plugins at one of its pages (Matt, 2026-12-04: "remove shop and rename it to plugins and place it
  /// under settings"): the Marketplace's ring went, and its list of sections is the page Settings' Plugins opens
  /// (lib/ui/market/marketplace_screen.dart). [section] is one of its rows' pages; [plugin] (a registry id, 'xbills',
  /// or a built-in's, 'codes') opens Discover at that plugin's page; [seek] is a setting on that page to light (a
  /// Settings search found it); [arg] is the section's own: a dev pack's id for `submit` (the form starts with that
  /// pack), a submission's sid for `mine` (marked and scrolled to). The page is the pane's, with Settings' list in the
  /// list's place and Plugins marked on it, as a section's own page is; with none of them it is Plugins' own page.
  void plugins({String? section, String? plugin, String? seek, String? arg}) {
    // None in a browser, however they are asked for (a key, a link, an old way in): it has nowhere to keep a plugin
    // (lib/web/app.dart).
    if (Sms.browser) return;
    if (_side.currentState == null) {
      // Asked for before the first frame (`ui.openSettings('plugin-spam')`, a link): once there is a list.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _side.currentState != null) plugins(section: section, plugin: plugin, seek: seek, arg: arg);
      });
      return;
    }
    // Which page: the one named; Discover for a plugin, a setting or a search; and Discover for one not offered now
    // (developer mode off, an admin signed out).
    var id = section;
    if (id == null && (plugin != null || seek != null || arg != null)) id = 'discover';
    if (id == null) return settings('plugins');
    if (!marketOffered(id, AppState.of(context))) id = 'discover';
    _settingsList();
    show(MarketSectionScreen(id, plugin: plugin, seek: seek, arg: arg, key: ValueKey('plugins-$id-${plugin ?? ''}-${seek ?? ''}-${arg ?? ''}')), showing: 'settings', section: 'plugins');
  }

  /// Opens the address book: a press on someone in it opens the conversation with them.
  void contacts() => show(const ContactsScreen(key: ValueKey('contacts')), showing: 'contacts');

  /// Opens the call this device is in: its bar's press, and Back to the call on its floating picture (GMFB-64). A
  /// developer design draws the call as a page of its own on a phone; beside the list a circle's space opens in its
  /// circle, the call over its chat (SpaceSplit); else the Voice page.
  void openCall() {
    if (!_wide && openSpaceCall(context)) return;
    final s = Voice.instance.session;
    if (_wide && s != null && s.channel.hangout && Circles.instance.circleOf(s.channel) != null) return openSpace(s.channel);
    go('voice');
  }

  /// One of the pill's rings is pressed. A new chat and the contacts open in the pane; Settings takes the list's
  /// place with its page in the pane; Messages and Archive are the list itself, and put away whatever was open.
  void go(String id, {bool selectAll = false}) {
    switch (id) {
      case 'new':
        // A new chat, a group, or a voice call (Matt, 2026-11-15: "The new button should also ask for new chat, group
        // or voice call").
        showChoices(context, title: 'Start something new', choices: [
          Choice('New chat', Lucide.messageSquarePlus, () => compose()),
          Choice('New group', Lucide.users, () => show(const NewGroupScreen(key: ValueKey('new-group')), showing: 'new')),
          Choice('New space', LucideMore.headphones, () => show(const NewChannelScreen(key: ValueKey('new-voice')), showing: 'new')),
          // A circle: people and a sidebar of their own spaces (lib/ui/circles).
          Choice('New circle', Lucide.circle, () => show(const NewCircleScreen(key: ValueKey('new-circle')), showing: 'new')),
          // Its invite link pasted: in at once, its spaces in the list's place.
          Choice('Join a circle by link', Lucide.link2, _joinByLink),
          // A Discord server's voice channels as a group of spaces (lib/ui/space_groups_ui.dart): voice, so not in a
          // browser, which has no calls yet (Sms.callsHere).
          // Not in the App Store build (lib/store_build.dart): it carries Discord people's voices and words to people outside
          // Discord, which Discord's rules for bots ask more of than this build says.
          if (Sms.callsHere && !StoreBuild.on) Choice('Add a Discord server', Lucide.link, () => show(const AddDiscordScreen(key: ValueKey('add-discord')), showing: 'new')),
        ]);
      case 'contacts':
        contacts();
      case 'wallet':
        // The wallet's own page (lib/ui/wallet/wallet_home.dart), as the rail's ring opens it.
        openWallet();
      case 'voice':
        // Voice channels, and the call you're in (lib/ui/voice_screen.dart).
        show(const VoiceScreen(key: ValueKey('voice')), showing: 'voice');
      case 'settings':
        settings();
      default:
        if (_showing != null) close();
        final side = _side.currentState;
        if (side == null) return;
        // The Archived list as it stands, unless Settings is over it or it is asked for with everything chosen.
        if (id == 'archive' && _archivedOpen && !settingsOpen && !selectAll) return;
        side.popUntil((r) => r.isFirst);
        if (id != 'archive') return;
        final route = SwipeBackRoute<void>(
          swipeable: _overList,
          transitionDuration: const Duration(milliseconds: 200),
          reverseTransitionDuration: const Duration(milliseconds: 160),
          pageBuilder: (context, _, _) => ConversationsScreen(archived: true, selectAll: selectAll),
          // Slid in, not faded: a fading page is drawn apart and laid over the list under it on every frame (an
          // emulator's pass over every page, 2026-11-17: 11 to 17 ms a frame opening an empty Archive, where every
          // other page drew in 2 to 3).
          transitionsBuilder: _slide,
        );
        setState(() => _archive = route);
        side.push(route);
        route.popped.then((_) {
          if (mounted && _archive == route) setState(() => _archive = null);
        });
    }
  }

  /// Asks for a circle's invite link and joins it: in at once, its spaces in the list's place.
  void _joinByLink() => askCircleWords(context, title: 'Join a circle', hint: 'Paste the invite link someone sent you, or its invite word.', then: (text) async {
        // A blend's invite pasted here: which of this device's circles to bring in is asked (it was answered "That isn't
        // a circle's invite link").
        if (BlendInvite.isIn(text)) {
          openBlendInvite(context, text);
          return;
        }
        var link = Circles.linkIn(text) ?? text;
        // An invite word, as satellite.im/c/bookclub or the word alone (lib/circles/invite_word.dart): the relay is asked
        // for the circle's link it is.
        final word = Circles.linkIn(text) == null ? (inviteWordIn(text) ?? (text.contains('/') ? null : tidyInviteWord(text))) : null;
        if (word != null) {
          try {
            final got = await InviteWords().resolve(word);
            if (!mounted) return;
            if (got == null) return toast(context, 'No circle has the invite word "$word".', tone: GlacierToastTone.danger);
            link = got;
          } catch (e) {
            if (mounted) toast(context, 'Couldn\'t look up "$word": ${e is InviteRelayError ? e.message : e}', tone: GlacierToastTone.danger);
            return;
          }
        }
        // On another relay than this app's (the link says which, GMFB-25): said, in place of joining rooms nobody is in.
        final away = circleLinkElsewhere(link);
        if (away != null) return toast(context, away, tone: GlacierToastTone.danger);
        final c = Circles.instance.joinLink(link);
        if (c == null) {
          toast(context, 'That isn\'t a circle\'s invite link.', tone: GlacierToastTone.danger);
          return;
        }
        openCircle(c, land: true);
      });

  /// The rail's plus under the circles: a new circle, or one joined by its link.
  void _addCircle() => showChoices(context, title: 'Add a circle', choices: [
        Choice('New circle', Lucide.circle, () {
          if (circleOpen) leaveCircle();
          show(const NewCircleScreen(key: ValueKey('new-circle')), showing: 'new');
        }),
        Choice('Join a circle by link', Lucide.link2, _joinByLink),
      ]);

  /// A circle pressed in the rail: opened in the list's place, or, already open, back to its spaces.
  void _railCircle(Circle c) {
    if (_circleSeed == c.seed && circleOpen) return _circleGo(CircleDock.spaces);
    if (_loosePage) close();
    openCircle(c);
  }

  /// How the app is got round, as chosen in Settings › Developer (lib/ui/nav_style.dart).
  NavStyle get _style => NavStyle.of(AppState.of(context));

  /// The rings the app's own navigation has, in the pill's order: New, Messages, Contacts, Archive and Settings.
  List<NavItem> _appRings(int archivedCount) => [
        // A plain plus that says New: it starts a chat, a group or a space (Matt, 2026-11-17: "change the new chat
        // button to be a generic plus button and change the tooltip to simply say \"new\"").
        const NavItem(id: 'new', icon: Lucide.plus, label: 'New'),
        // Home, in Uplink's own mark (Matt, 2026-12-08: "Set the chat bubble icon to the uplink icon and convert it to be
        // a global \"home\" button"): from anywhere, back to the conversations with nothing open over them ([_dockGo]).
        NavItem(id: 'messages', icon: uplinkLogoIcon, label: 'Home', count: messagesUnread.value, logo: true),
        // Contacts with how many friend requests wait for an answer there (lib/ui/username_friends.dart). On a computer
        // paired with a phone too, whose Contacts show the same requests: it was left at nothing there, so a request
        // came with no number anywhere (Matt, 2026-12-10: "New friend requests don't update notification badge").
        NavItem(id: 'contacts', icon: Lucide.users, label: 'Contacts', count: Buddies.instance.waiting),
        NavItem(id: 'archive', icon: Lucide.archive, label: 'Archive', count: archivedCount, menu: _archiveRows),
        // No Marketplace ring (Matt, 2026-12-04: "remove shop and rename it to plugins and place it under settings"): the
        // plugins are Settings › Plugins, so Settings counts the updates waiting there, as the ring did, beside who has
        // joined of those watched for (Settings › Friends joining).
        NavItem(id: 'settings', icon: Lucide.settings, label: 'Settings', count: Me.instance.unseen + MarketState.instance.updates.length, menu: _settingsRows),
      ];

  /// The ring that is the page shown: none while a circle is open, whose face the rail marks instead.
  String get _activeRing => _showing ?? (settingsOpen ? 'settings' : (_archivedOpen ? 'archive' : (circleOpen ? 'circle' : (_workspace != null ? 'workspace' : 'messages'))));

  /// The side's own tones (ink.css, "Uplink's own look"): `.app-side` on the list beside an open page, with
  /// `.app-rail` on the rail and its line. Only Uplink's look gives the classes a colour; under any other they change
  /// nothing.
  static Widget _sideTone(Widget child, {bool rail = false, bool on = true}) => !on ? child : GlacierScope(classes: rail ? const {'app-side', 'app-rail'} : const {'app-side'}, child: child);

  /// The rail (NavStyle.rail): Home, the circles, New and Contacts under them, and at its foot your face and Settings,
  /// unless the profile panel is laid over its foot ([panel]), the room it leaves for that [footRoom].
  Widget _rail({bool panel = false, double footRoom = 0}) => ValueListenableBuilder<int>(
        valueListenable: archivedUnread,
        builder: (context, _, _) => ListenableBuilder(
          listenable: Listenable.merge([Me.instance, Voice.instance, Buddies.instance, Circles.instance, MarketState.instance, InstalledPlugins.instance, Inbox.instance.changes, messagesUnread, Account.instance]),
          builder: (context, _) {
            final rings = _appRings(_archiveBadge);
            final files = _railFiles;
            return NavRail(
              circles: Circles.instance.all,
              openCircle: circleOpen ? _circleSeed : null,
              home: rings.firstWhere((r) => r.id == 'messages'),
              // Not Archive (Matt, 2026-12-04: "remove archived from the navigation rail"): the archived ones are a
              // row at the foot of Messages, with how many of them are unread (lib/ui/conversations.dart). Open, they
              // are in Messages' place, so Home is the ring lit, and pressing it goes back to Messages.
              // My files under Contacts, as a folder, where it had been a row under the list's search (Matt, 2026-12-10:
              // "Move the \"your files\" to a file folder under the friends icon in the navigation rail instead of in the
              // sidebar"); there only with an account signed in to and a build with Files, as the row was.
              // The wallet under them, in its own page the whole window's (Matt, 2026-12-10: "add a wallet icon in the
              // sidebar to open the wallet"; lib/ui/wallet/wallet_home.dart): not in the App Store build, which has no
              // wallet (lib/store_build.dart).
              items: [
                for (final r in rings)
                  if (r.id != 'messages' && r.id != 'archive') ...[r, if (r.id == 'contacts' && files != null) files, if (r.id == 'contacts' && !StoreBuild.on) _railWallet],
              ],
              active: _activeRing == 'archive' ? 'messages' : (_activeRing == 'files:mine' ? 'files' : _activeRing),
              onSelect: (id) => id == 'files' ? _openMyFiles() : (id == 'wallet' ? openWallet() : _dockGo(id)),
              onCircle: _railCircle,
              onCircleMenu: (c) => showCircleMenu(context, c),
              onAddCircle: _addCircle,
              // The networks' workspaces after the circles (lib/inbox/workspaces.dart; Matt, 2026-12-08).
              workspaces: [
                for (final (n, ws) in allWorkspaces())
                  () {
                    final counts = workspaceCounts(n, ws);
                    return RailWorkspace(network: n, workspace: ws, unread: counts.unread, mentions: counts.mentions);
                  }(),
              ],
              openWorkspace: _workspace != null ? _workspaceKey : null,
              onWorkspace: _railWorkspace,
              onWorkspaceMenu: (w) => showWorkspaceMenu(context, w.network, w.workspace),
              // In the person's own order, in folders as they made them (Matt, 2026-12-10: "I'd like to be able to tap
              // hold and drag (or click and drag) servers and circles to re organize them in the navigation rail").
              order: RailOrder.of(AppState.of(context)),
              // Share feedback above Settings: on a phone, where it was beside the search (lib/ui/conversations.dart).
              // Share feedback is a row under the search now (lib/ui/conversations.dart, QuickRow; Matt, 2026-11-20).
              onFeedback: null,
              // The whole profile, from the bubble's card: in a window of its own over the app (openProfileEditor).
              onProfile: Sms.followsPhone ? null : () => unawaited(openProfileEditor(context)),
              // Your face and Settings in the panel over the foot of the rail and the list (Matt, 2026-12-10: "make
              // the profile render over the bottom of the sidebar like discord does").
              foot: !panel,
              footRoom: footRoom,
            );
          },
        ),
      );

  /// My files' ring on the rail (lib/ui/files_space/my_files.dart), or null where there is no drive to show: no account
  /// signed in to (the drive is made from its key), or a browser whose build has no Files.
  NavItem? get _railFiles => Sms.filesHere && Account.instance.signedIn ? const NavItem(id: 'files', icon: Lucide.folder, label: Drive.name) : null;

  /// My files from the rail: in the pane, as its row under the list's search opened it (openMyFiles), with a circle open
  /// in the list's place put away first, as the rail's other places do ([_dockGo]).
  void _openMyFiles() {
    if (circleOpen || _circlePage) leaveCircle();
    show(const MyFilesScreen(key: ValueKey('my-files')), showing: 'files:mine');
  }

  /// The wallet's ring on the rail.
  static const _railWallet = NavItem(id: 'wallet', icon: LucideMore.wallet, label: 'Wallet');

  /// The wallet's own page (lib/ui/wallet/wallet_home.dart), from the rail: in the pane, with the list put away beside
  /// it while it is open, so the window is the wallet's, its sidebar and the place chosen; a circle open in the list's
  /// place is put away first, as the rail's other places do ([_dockGo]). Already open, it is left as it is.
  void openWallet() {
    if (circleOpen || _circlePage) leaveCircle();
    if (_showing == 'wallet' && _open != null) return;
    show(const WalletHome(key: ValueKey('wallet-home')), showing: 'wallet');
  }

  /// Your profile and Settings as a panel over the foot of the rail and the list together, as Discord's (Matt,
  /// 2026-12-10: "make the profile render over the bottom of the sidebar like discord does in this screenshot but
  /// replace the notification bell with the settings button"; lib/ui/profile_bubble.dart).
  Widget _profilePanel() => ListenableBuilder(
        listenable: Listenable.merge([Me.instance, MarketState.instance]),
        builder: (context, _) => ProfilePanel(
          key: const ValueKey('shell-profile-panel'),
          onOpenProfile: () => unawaited(openProfileEditor(context)),
          settings: _appRings(_archiveBadge).firstWhere((r) => r.id == 'settings'),
          settingsShown: _activeRing == 'settings',
          onSettings: () => _dockGo('settings'),
        ),
      );

  // The rings' own menus (Matt, 2026-11-14: "add a right click context menu to archive as well and settings to
  // quick jump to settings sections"): a press with the other button on a ring, or a long press where there is no
  // other button, hangs a small list over it (lib/ui/nav_bar.dart `NavItem.menu`). They were a sheet across the
  // window's foot, as the list's tabs' menus are, which for Settings' many sections Matt found "too large and way
  // too wide".

  /// The Archive ring's menu: the tabs' own two choices, for the conversations put away.
  List<Widget> _archiveRows(BuildContext context) {
    final n = archived.value;
    return [
      GlacierMenuLabel(child: Text(n == 0 ? 'Archive · nothing archived' : 'Archive · $n ${n == 1 ? 'conversation' : 'conversations'}')),
      GlacierMenuItem(icon: const AppIcon(Lucide.checkCheck, size: 16), onSelect: _archiveRead, child: const Tr('Mark all as read')),
      // Every archived conversation chosen at once, for the bar at the top to take back out or delete.
      if (n > 0) GlacierMenuItem(icon: const AppIcon(Lucide.listChecks, size: 16), onSelect: () => go('archive', selectAll: true), child: const Tr('Select all')),
    ];
  }

  /// The Settings ring's menu: Settings' sections by name, in their groups, each opening Settings there. They are
  /// the sections as they stand for this device and these choices (a plugin's own, while it is on). A group of
  /// several is under its name; one section alone needs none.
  List<Widget> _settingsRows(BuildContext context) {
    final model = SettingsModel(AppState.of(this.context));
    final groups = <String, List<SettingsSection>>{};
    for (final s in settingsSections) {
      if (s.listed && (s.when?.call(model) ?? true)) groups.putIfAbsent(s.group, () => []).add(s);
    }
    model.dispose();
    final rows = <Widget>[];
    for (final group in groups.entries) {
      if (rows.isNotEmpty) rows.add(const GlacierMenuSeparator());
      if (group.value.length > 1) rows.add(GlacierMenuLabel(child: Text(settingsGroupLabel(group.key))));
      for (final s in group.value) {
        final icon = s.icon;
        rows.add(GlacierMenuItem(icon: icon is AppIcon ? AppIcon(icon.icon, size: 16) : icon, onSelect: () => settings(s.id), child: Text(s.label)));
      }
    }
    return rows;
  }

  /// Marks every archived conversation that is unread as read, from the Archive ring's menu: where they are, with
  /// the archive left closed.
  Future<void> _archiveRead() async {
    final List<Conversation> unread;
    try {
      unread = (await Sms.instance.conversationsPage(archived: true)).items.where((c) => c.unread).toList();
    } catch (e) {
      if (mounted) toast(context, 'Couldn\'t read the archive: $e', tone: GlacierToastTone.danger);
      return;
    }
    if (!mounted) return;
    // Signal's, Telegram's and the rest archived, read on their networks too.
    final chats = [for (final n in Inbox.instance.ready) for (final c in n.archivedChats) if (c.unread > 0) (n, c)];
    for (final (n, c) in chats) {
      unawaited(n.markRead(c.id));
    }
    if (unread.isEmpty && chats.isEmpty) return toast(context, 'Nothing is unread in the archive');
    var failed = 0;
    for (final c in unread) {
      try {
        await Sms.instance.markRead(c.id);
      } catch (_) {
        failed++;
      }
    }
    if (!mounted) return;
    // The lists read their conversations again, and the Archive ring counts what is still unread.
    closed.value++;
    unawaited(countArchivedUnread());
    final n = unread.length + chats.length - failed;
    toast(
      context,
      failed == 0 ? '$n ${n == 1 ? 'conversation' : 'conversations'} marked as read' : '$n marked as read; $failed could not be',
      tone: failed == 0 ? GlacierToastTone.neutral : GlacierToastTone.danger,
    );
  }

  /// Closes what is open in the pane.
  void close() => _pane.currentState?.popUntil((r) => r.isFirst);

  /// Takes the list back to the conversations, from Archived or from Settings.
  void home() => _side.currentState?.popUntil((r) => r.isFirst);

  /// Says that [child] stands in a column of the window [width] wide, where it does: the list beside a pane.
  /// Always there, so the list keeps its place in the tree as the window changes: a width without end says the
  /// list is the whole window.
  Widget _column(bool beside, double width, Widget child) => HeaderColumn(left: 0, width: beside ? width : double.infinity, child: child);

  /// The way round: a new chat, the messages, the contacts, the archive with how many are in it, Settings with how
  /// many watched for have joined (Settings › Friends joining).
  Widget _pill({required bool upright}) => ValueListenableBuilder<int>(
        valueListenable: archivedUnread,
        builder: (context, _, _) => ListenableBuilder(
          listenable: Listenable.merge([Me.instance, Voice.instance, Buddies.instance, Circles.instance, MarketState.instance, InstalledPlugins.instance, Inbox.instance.changes, messagesUnread]),
          builder: (context, _) {
            // A circle in the list's place: its own dock, Home first (lib/ui/circles/circle_dock.dart).
            // Not where every page has the same navigation (NavStyle.unified): the app's own rings stay.
            final circle = circleOpen && _circleSeed != null && !_style.unified ? Circles.instance.bySeed(_circleSeed!) : null;
            if (circle != null) {
              return NavPill(
                key: const ValueKey('circle-dock'),
                upright: upright,
                hue: circle.hue,
                active: _showing == CircleDock.settings || _showing == CircleDock.newSpace ? _showing! : CircleDock.spaces,
                onSelect: _circleGo,
                items: CircleDock.items(circle, canEdit: Circles.instance.can(circle, CirclePerm.spaces)),
              );
            }
            return NavPill(
            upright: upright,
            active: _activeRing,
            onSelect: _dockGo,
            items: _appRings(_archiveBadge),
          );
          },
        ),
      );

  /// How many rings the pill has: what a window must be tall enough for, to have it stood up. The most any dock has:
  /// a circle's five (Home, Spaces, Members, New space, Settings) and the app's own five, since the Marketplace's ring
  /// went (Matt, 2026-12-04); a list leaves room for the one it has.
  static const _rings = 5;

  /// The rings on the pill now: a circle's while one is open, else the app's five.
  int get _dockRings {
    final c = circleOpen && _circleSeed != null && !_style.unified ? Circles.instance.bySeed(_circleSeed!) : null;
    return c == null ? _appRings(0).length : CircleDock.items(c, canEdit: Circles.instance.can(c, CirclePerm.spaces)).length;
  }

  static Widget _lightsIf(bool on, Widget child) => on ? TopBarLights(child: child) : child;

  /// [child] told its own box is the screen's size, so the list and the pane each lay out for their share.
  Widget _sized(Widget child) => LayoutBuilder(
        // The screens measure themselves against the screen they are on: here that is their share of the window.
        builder: (context, box) => MediaQuery(data: MediaQuery.of(context).copyWith(size: Size(box.maxWidth, box.maxHeight)), child: child),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= AppShell.wideAt;
      _wide = wide;
      // The circle whose members are in the aside, while it is still one of this device's.
      final membersOf = _membersOf == null ? null : Circles.instance.bySeed(_membersOf!);
      // Beside the chat on a window wide enough for three columns, which gives it its width; over the page's end on a
      // phone or a folding phone opened out.
      _dragged ??= PaneWidth.of(AppState.of(context), 'list');
      _membersDragged ??= PaneWidth.of(AppState.of(context), 'members');
      _threadDragged ??= PaneWidth.of(AppState.of(context), 'thread');
      // The navigation chosen (Settings › Developer): the rail is a column of its own at the window's left, the list
      // and the pane to its right; on a phone a page opened over the list covers it too.
      final style = _style;
      final railed = style == NavStyle.rail;
      // The dock icon counts the archive only beside an Archive ring ([dockCount]): counted again, after this frame,
      // where the navigation chosen is another.
      if (_archiveRing == railed) {
        _archiveRing = !railed;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _updateBadge();
        });
      }
      final railW = railed ? NavRail.width(t) + MediaQuery.paddingOf(context).left : 0.0;
      final room = box.maxWidth - railW;
      // A circle's members beside the chat only where there is room for three columns (AppShell.membersBesideAt).
      final membersBeside = wide && room >= AppShell.membersBesideAt;
      _membersBeside = membersBeside;
      // The list put away (KeyCommand.toggleSidebar): the pane takes its room. With nothing open the list comes back,
      // so the window is never empty.
      // The wallet's page is the whole window's (lib/ui/wallet/wallet_home.dart): the list is away while it is open.
      final hidden = wide && (_sideHidden || _showing == 'wallet') && _open != null;
      // The title strip's toggle is told how the list stands, after this frame (it is built beside the frame).
      final canHide = wide && _open != null && _showing != 'wallet';
      WidgetsBinding.instance.addPostFrameCallback((_) => history.sideIs(hidden: hidden, can: canHide));
      final side = hidden ? 0.0 : wide ? AppShell.sideWidthAt(room, _dragged) : room;
      // Where the pane starts and how much room it has: all the window on a phone.
      final paneStart = wide ? railW + side + (isBevelChrome(t) || hidden ? 0 : 1) : 0.0;
      final paneRoom = box.maxWidth - paneStart;
      // A thread in the aside (never with the members: one at a time). Beside the page where the pane has room for
      // both; in the page's place where it has not (a narrow window, a phone's), put away by its cross or by back.
      final aside = membersOf == null ? _asideNow : null;
      final asideBeside = aside != null && wide && paneRoom >= ShellAside.besideAt;
      final asideOver = aside != null && !asideBeside;
      // The members beside the chat are as wide as they were dragged (the line between them, below); over a phone's
      // page, as wide as they are made.
      final asideW = membersOf != null
          ? (membersBeside ? AppShell.membersWidthAt(t, paneRoom, _membersDragged) : math.min(CircleMembersAside.widthOf(t) + t.space(6), box.maxWidth * 0.86))
          : aside == null
              ? 0.0
              : (asideBeside ? AppShell.threadWidthAt(paneRoom, _threadDragged) : paneRoom);
      // A wide phone has the pill stood up at its right, where the window is tall enough for it (not a small phone
      // on its side). The strip is as wide as the pill and its room, and clear of anything cut into the screen's edge.
      final edges = MediaQuery.paddingOf(context);
      // No longer: beside a pane the pill floats over the list's foot, as on the Mac (Matt, 2026-11-14: "there is a
      // reserved spot for the navbar instead of the nav floating over the left sidebar"). It had a strip of its own
      // at the window's right.
      // The rail chosen in Settings › Developer: the lists leave only a step at their end, there being no pill.
      final rail = railed;
      // Folded, it stands up too (Matt, 2026-11-14: "Folded: make it vertical"), floating in the list's bottom right
      // corner, with no strip: on a narrow screen every bit of width is the list's.
      // Dial-Up's taskbar is always a strip along the foot (NavPill), never stood up in a corner.
      final dialup = isBevelChrome(t);
      final docked = !railed && !dialup && !wide && !Sms.computer && box.maxHeight - edges.vertical >= NavPill.railHeight(t, _rings) + t.lenOf('8rem');
      // A page that has finished sliding over the list covers all of it.
      final covered = !wide && _open != null && _open!.animation?.status == AnimationStatus.completed;
      // Your profile and Settings in a panel over the foot of the rail and the list, as Discord's (ProfilePanel): beside
      // the rail with the list there, and a profile to show (not a computer that only follows its phone). With the list
      // put away the rail keeps them at its own foot.
      final panel = railed && !hidden && !Sms.followsPhone;
      final panelRoom = panel ? ProfilePanel.roomOf(t) : 0.0;
      return _ShellScope(
        shell: this,
        wide: wide,
        rail: rail,
        panel: panel,
        docked: docked,
        thread: _open == null ? null : _thread,
        showing: _open == null ? null : _showing,
        aside: aside?.id,
        rings: _dockRings,
        child: PopScope(
          canPop: !(_paneBack || _sideBack || (!membersBeside && membersOf != null) || asideOver),
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            // Over a phone's page the members aside is what back puts away first.
            if (!membersBeside && membersOf != null) return closeCircleMembers();
            // A thread standing in its page's place likewise.
            if (asideOver) return closeAside();
            // Beside Settings' list its page is all there is to go back from: back leaves Settings whole.
            if (wide && settingsOpen && _showing == 'settings' && (_open?.isCurrent ?? false)) return go('messages');
            // What is open closes first; then the list goes back from Archived or Settings, or stops choosing.
            (_paneBack ? _pane : _side).currentState?.maybePop();
          },
          // A mouse's side buttons go back and forward, as they do in a browser.
          child: Listener(
            onPointerDown: (e) {
              if (e.buttons & kBackMouseButton != 0) {
                back();
              } else if (e.buttons & kForwardMouseButton != 0) {
                forward();
              }
            },
            child: ColoredBox(
            color: t.color('glacier-bg'),
            child: Stack(children: [
              if (railed)
                PositionedDirectional(
                  key: const ValueKey('shell-rail'),
                  start: 0,
                  top: 0,
                  bottom: 0,
                  width: railW,
                  child: _sideTone(rail: true, Offstage(offstage: covered, child: TickerMode(enabled: !covered, child: _rail(panel: panel, footRoom: panelRoom + (dialup ? 0 : ProfilePanel.fadeOf(t)) + edges.bottom)))),
                ),
              if (railed) PositionedDirectional(key: const ValueKey('shell-rail-rule'), start: railW, top: 0, bottom: 0, width: 1, child: Offstage(offstage: covered, child: _sideTone(rail: true, Builder(builder: (context) => ColoredBox(color: context.tokens.color('app-rail-rule')))))),
              PositionedDirectional(
                key: const ValueKey('shell-side'),
                start: railW + (railed ? 1 : 0),
                top: 0,
                bottom: 0,
                width: hidden ? 0 : side - (railed ? 1 : 0),
                // The list is a panel of its own tone, beside an open page and alone on a folded phone alike (Matt,
                // 2026-12-03: "The sidebar darkness looks good on unfolded it just looks too light on the folded phone
                // view").
                child: _sideTone(Offstage(
                  offstage: covered || hidden,
                  child: TickerMode(
                    enabled: !covered,
                    // The list is at the window's left: on the Mac its header leaves the window's three buttons room.
                    child: TopBarLights(child: HeaderCover(
                      covered: !wide && _open != null,
                      // Beside a pane the list is a column of the window: what hangs under its header (the update
                      // banner) is as wide as the list, not laid across list and pane both.
                      // Dial-Up beside a pane: the whole list in the era's raised window border, as its other windows
                      // are (_SideFrame).
                      // Not where the look's windows have no border of their own (`--app-chrome-frames: none`,
                      // Runestone): the list and the pane beside it are then two panels of one frame, their headings
                      // on one line (Matt, 2026-11-27: "two panels next to each other don't line up").
                      child: _column(wide, side, _SideFrame(on: dialup && wide && t.raw('app-chrome-frames')?.trim() != 'none', child: _sized(Stack(children: [
                        Positioned.fill(
                          child: NotificationListener<NavigationNotification>(
                            onNotification: (n) {
                              if (n.canHandlePop != _sideBack) setState(() => _sideBack = n.canHandlePop);
                              return false;
                            },
                            child: NotificationListener<ScrollNotification>(
                              onNotification: _pillHeard,
                              child: AppShell._apart(Navigator(
                              key: _side,
                              observers: _sideObservers,
                              onGenerateRoute: (_) => PageRouteBuilder<void>(pageBuilder: (context, _, _) => const ConversationsScreen()),
                            )),
                            ),
                          ),
                        ),
                        // Under the panel, the list's own tone rising out of nothing: what scrolls down to it fades out
                        // and is gone behind it, not drawn at full brightness round the panel (Matt, 2026-12-10: "Add a
                        // gradient overlay beneath the profile banner at the bottom of the sidebar so that content
                        // behind it is faded behind it instead of the content being full brightness and blending in to
                        // the profile"). Over the list, under the call banner that stands above the panel; the rail's
                        // in its own tone below. Not under the bevelled chrome, whose eras drew no fades and whose list
                        // wears a raised frame.
                        if (panel && !dialup)
                          PositionedDirectional(
                            key: const ValueKey('shell-profile-fade-side'),
                            start: 0,
                            end: 0,
                            bottom: 0,
                            height: edges.bottom + panelRoom + ProfilePanel.fadeOf(t),
                            child: IgnorePointer(child: _ProfileFade(solid: edges.bottom + panelRoom - ProfilePanel.gapOf(t))),
                          ),
                        // In a space's call beside the pane the list stays as it is: the call is the top of the space's
                        // page in the pane, its chat under it (SpaceSplit; Matt, 2026-11-23: "leaving the sidebar
                        // unchanged so you can still quickly navigate the circle").
                        // The way round floats over the list's end, clear of the bar at the foot of a phone's
                        // screen; the list leaves it room (AppShell.pillRoom). Not on a wide phone, where it
                        // stands at the window's right.
                        // On a phone Settings is a page over the list, with its own way back and no bar under it.
                        PositionedDirectional(
                            start: docked ? null : 0,
                            end: docked ? edges.right : 0,
                            // Dial-Up's taskbar is silver down to the screen's edge, under the bar at its foot.
                            bottom: dialup ? 0 : edges.bottom,
                            child: IgnorePointer(
                              ignoring: !wide && settingsOpen && !style.unified,
                              child: AnimatedOpacity(
                                opacity: !wide && settingsOpen && !style.unified ? 0 : 1,
                                duration: const Duration(milliseconds: 160),
                                // Held to its corner as it shrinks: the foot's middle, or the corner it stands in.
                                // The rail is the navigation: nothing at the list's foot.
                                child: railed
                                        ? const SizedBox.shrink()
                                    : dialup
                                        ? ColoredBox(
                                            key: const ValueKey('taskbar'),
                                            color: DialupColors.of(t).chrome,
                                            child: Padding(padding: EdgeInsets.only(bottom: edges.bottom), child: _pill(upright: false)),
                                          )
                                    : docked
                                        ? ScaleTransition(
                                            key: const ValueKey('pill-scale'),
                                            scale: _pillScale,
                                            alignment: Alignment.bottomRight,
                                            child: _pill(upright: true),
                                          )
                                        // Laid along the list's foot it keeps the list's width as it grows smaller:
                                        // laid out wider by as much as it is scaled down, so the room round it stays
                                        // the same on its sides as under it (Matt, 2026-11-16: "make the navbar width
                                        // fit the full sidebar ... make the space on the left and right even to the
                                        // space on the bottom").
                                        : LayoutBuilder(
                                            key: const ValueKey('pill-scale'),
                                            builder: (context, box) => AnimatedBuilder(
                                              animation: _pillScale,
                                              child: _pill(upright: false),
                                              builder: (context, pill) {
                                                final k = _pillScale.value;
                                                final tall = NavPill.clearance(t) - NavPill.inset(t);
                                                return SizedBox(
                                                  width: box.maxWidth,
                                                  height: tall * k,
                                                  child: OverflowBox(
                                                    minWidth: box.maxWidth / k,
                                                    maxWidth: box.maxWidth / k,
                                                    minHeight: tall,
                                                    maxHeight: tall,
                                                    alignment: Alignment.bottomCenter,
                                                    child: Transform.scale(scale: k, alignment: Alignment.bottomCenter, child: pill),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                              ),
                            ),
                          ),
                        // The call you're in: a banner just above the dock (Matt, 2026-11-15: "switch the active
                        // call to be a banner again in the sidebar just above the navigation bar"); not while the call
                        // itself is open, nor under a page on a phone. Beside a dock stood up, it keeps clear of it.
                        // Beside the call's own space in the pane (SpaceSplit) the call is there to see: the banner is for
                        // looking at another space.
                        if (_showing != 'voice' && !(!wide && (settingsOpen || _open != null)) && !(wide && (_paneShowsCall || OpenSpaces.isCall(Voice.instance.session))))
                          PositionedDirectional(
                            start: t.space(3),
                            end: docked ? edges.right + NavPill.railWidth(t) : t.space(3),
                            bottom: edges.bottom + (panel ? panelRoom - ProfilePanel.gapOf(t) : railed ? t.space(3) : dialup ? NavPill.taskbarHeight + t.space(2) : docked ? NavPill.inset(t) : (NavPill.clearance(t) - NavPill.inset(t)) * (Sms.computer ? pillScrolledScale : 1) + t.space(2)),
                            child: CallBanner(onOpen: openCall),
                          ),
                      ])))),
                    )),
                  ),
                )),
              ),
              // Under the panel the rail's tone too (the list's is in its own stack, under the call banner): what scrolls
              // down to the panel fades out behind it ([_ProfileFade]).
              if (panel && !dialup)
                PositionedDirectional(
                  key: const ValueKey('shell-profile-fade-rail'),
                  start: 0,
                  width: railW,
                  bottom: 0,
                  height: edges.bottom + panelRoom + ProfilePanel.fadeOf(t),
                  child: Offstage(offstage: covered, child: IgnorePointer(child: _sideTone(rail: true, _ProfileFade(solid: edges.bottom + panelRoom - ProfilePanel.gapOf(t))))),
                ),
              // Your profile and Settings over the foot of the rail and the list together, its face out past its start;
              // under a page that slides over the list, and gone with it.
              if (panel)
                PositionedDirectional(
                  // The face a gap in from the window's edge, as the panel's end is from the list's (Matt, 2026-12-10:
                  // "i want the profile picture to align to the left still i just wanted a little bit of white space to
                  // it's left"); the panel's end where it was.
                  start: edges.left + ProfilePanel.gapOf(t),
                  width: railW + side - ProfilePanel.gapOf(t) * 2 - edges.left,
                  bottom: edges.bottom + ProfilePanel.gapOf(t) + ProfilePanel.standOf(t),
                  child: Offstage(offstage: covered, child: TickerMode(enabled: !covered, child: _sideTone(_profilePanel()))),
                ),
              // Under a phone's or a tablet's status bar the bar is one colour across (Matt, 2026-12-03: "The navbar and
              // sidebar color split bleeds into the top bar on android where the time and everything is"): beside an
              // open page the page's, over the rail and the list, whose tones begin under it; on a folded phone the
              // list's, which fills the rest of the bar. A computer's window has no status bar over it (no top padding),
              // so its rail and list run the window's height.
              // On Android the bar is laid across the whole window instead, further up (AppShell.androidBar).
              if (!dialup && edges.top > 0 && (railed || wide) && !AppShell.androidBar)
                PositionedDirectional(key: const ValueKey('shell-status-bar'), start: 0, top: 0, height: edges.top, width: railW + (hidden ? 0 : side), child: IgnorePointer(child: _sideTone(on: !wide, Builder(builder: (context) => ColoredBox(color: context.tokens.color('glacier-bg')))))),
              // The line between the list and the pane. Not under Dial-Up, where the list's own raised border ends it
              // (_SideFrame): the strip of teal desktop that stood there is gone (Matt, 2026-11-17: "remove the teal
              // divider line that we have on the dial up theme to the right of the sidebar, instead we should just use
              // the normal border here wrapping the whole sidebar in the standard border like we do for the rest of
              // elements").
              if (wide && !dialup && !hidden) PositionedDirectional(key: const ValueKey('shell-rule'), start: railW + side, top: 0, bottom: 0, width: 1, child: ColoredBox(color: t.color('app-rule'))),
              PositionedDirectional(
                key: const ValueKey('shell-pane'),
                start: wide ? railW + side + (dialup || hidden ? 0 : 1) : 0,
                top: 0,
                bottom: 0,
                end: (membersBeside && membersOf != null) || asideBeside ? asideW + 1 : 0,
                // With nothing open on a narrow screen the pane is empty air over the list: touches go through.
                // Over all of a narrow window, a page is at the window's left too.
                // With the list put away the pane is at the window's left, and leaves the Mac's three buttons room.
                child: _lightsIf(!wide || (hidden && !railed), IgnorePointer(
                  ignoring: !wide && _open == null,
                  child: _sized(NotificationListener<NavigationNotification>(
                    onNotification: (n) {
                      if (n.canHandlePop != _paneBack) setState(() => _paneBack = n.canHandlePop);
                      return false;
                    },
                    child: AppShell._apart(Navigator(
                      key: _pane,
                      observers: _paneObservers,
                      onGenerateRoute: (_) => PageRouteBuilder<void>(opaque: false, pageBuilder: (context, _, _) => const _Base()),
                    )),
                  )),
                )),
              ),
              // A circle's members in an aside at the window's end (lib/ui/circles/members_drawer.dart): beside the chat
              // on a wide window, a line between them; on a phone over the page's end, the rest of the page dimmed
              // and a touch on it putting the aside away.
              if (membersOf != null && !membersBeside)
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('circle-members-scrim'),
                    behavior: HitTestBehavior.opaque,
                    onTap: closeCircleMembers,
                    child: ColoredBox(color: t.sheetScrim),
                  ),
                ),
              if (membersOf != null && membersBeside) PositionedDirectional(end: asideW, top: 0, bottom: 0, width: 1, child: ColoredBox(color: t.color('app-rule'))),
              if (membersOf != null)
                PositionedDirectional(
                  end: 0,
                  top: 0,
                  bottom: 0,
                  width: asideW,
                  child: CircleMembersAside(
                    key: ValueKey('members-aside-${membersOf.seed}'),
                    seed: membersOf.seed,
                    onClose: closeCircleMembers,
                    // The circle's invite drawer, as Add people at the top of the members drawer opened it; raised from
                    // inside the frame, so what it opens finds the shell.
                    onAddPeople: () {
                      final c = Circles.instance.bySeed(membersOf.seed);
                      if (c != null) unawaited(showCircleInvite(_side.currentContext ?? context, c));
                    },
                  ),
                ),
              // A thread in the aside (lib/ui/thread_aside.dart): at the window's end beside the page, a line between
              // them, or in the page's place where the pane has no room for both. Told its own size, as the pane is.
              if (asideBeside) PositionedDirectional(end: asideW, top: 0, bottom: 0, width: 1, child: ColoredBox(color: t.color('app-rule'))),
              if (aside != null)
                PositionedDirectional(
                  key: const ValueKey('shell-aside'),
                  end: 0,
                  top: 0,
                  bottom: 0,
                  width: asideW,
                  child: _sized(KeyedSubtree(key: ValueKey('aside-${aside.id}'), child: aside.builder(context, closeAside))),
                ),
              // The line between the list and the pane, dragged to make the list wider or narrower; double clicked,
              // as it was made. Over both, so the pointer finds it on either side of the line. Not while a circle's
              // members are over the page, the list dimmed under them.
              if (wide && !hidden && (membersOf == null || membersBeside))
                PositionedDirectional(
                  key: const ValueKey('shell-split'),
                  start: railW + side + (dialup ? 0 : 0.5) - SplitHandle.widthOf(context) / 2,
                  top: 0,
                  bottom: 0,
                  width: SplitHandle.widthOf(context),
                  child: SplitHandle(
                    label: 'Resize the list',
                    onDrag: (dx) => setState(() => _dragged = AppShell.sideWidthAt(room, AppShell.sideWidthAt(room, _dragged) + dx)),
                    onDone: () => PaneWidth.keep(AppState.of(context), 'list', _dragged),
                    onReset: () {
                      setState(() => _dragged = null);
                      PaneWidth.keep(AppState.of(context), 'list', null);
                    },
                  ),
                ),
              // The line between the chat and a circle's members beside it, dragged the same way (Matt, 2026-12-04:
              // "allow resizing the members list aside like the sidebar"): toward the chat makes the members wider,
              // whichever side of the window they are at (the end: the left in Arabic or Hebrew; the handle says how
              // far it went toward the end). Not over a phone's page, where the aside is as wide as it is made.
              if (membersOf != null && membersBeside)
                PositionedDirectional(
                  key: const ValueKey('members-split'),
                  end: asideW + 0.5 - SplitHandle.widthOf(context) / 2,
                  top: 0,
                  bottom: 0,
                  width: SplitHandle.widthOf(context),
                  child: SplitHandle(
                    label: 'Resize the members list',
                    onDrag: (dx) => setState(() => _membersDragged = AppShell.membersWidthAt(t, paneRoom, AppShell.membersWidthAt(t, paneRoom, _membersDragged) - dx)),
                    onDone: () => PaneWidth.keep(AppState.of(context), 'members', _membersDragged),
                    onReset: () {
                      setState(() => _membersDragged = null);
                      PaneWidth.keep(AppState.of(context), 'members', null);
                    },
                  ),
                ),
              // The line between the chat and a thread beside it, dragged as the members' is (Matt, 2026-12-10: "make the
              // thread aside resizable like the member list"). Not where the thread stands in the page's place.
              if (asideBeside)
                PositionedDirectional(
                  key: const ValueKey('thread-split'),
                  end: asideW + 0.5 - SplitHandle.widthOf(context) / 2,
                  top: 0,
                  bottom: 0,
                  width: SplitHandle.widthOf(context),
                  child: SplitHandle(
                    label: 'Resize the thread',
                    onDrag: (dx) => setState(() => _threadDragged = AppShell.threadWidthAt(paneRoom, AppShell.threadWidthAt(paneRoom, _threadDragged) - dx)),
                    onDone: () => PaneWidth.keep(AppState.of(context), 'thread', _threadDragged),
                    onReset: () {
                      setState(() => _threadDragged = null);
                      PaneWidth.keep(AppState.of(context), 'thread', null);
                    },
                  ),
                ),
              // Under Android's status bar one solid strip from edge to edge, over the list, the page and anything beside
              // it, at every width (Matt, 2026-12-09: "make android top bar one solid color across the app (the dark
              // color we use for the navigation rail) right now it is divided into two sections for the sidebar area and
              // the main chat window"). The list's tone, with the list's hairline under it, not the rail's near-black
              // (Matt, 2026-12-10: "add a hairine border below the android titlebar and make it the middle dark color not
              // straight black (same color as the sidebar)"). Its icons follow the strip, light on a dark one. Not under
              // a call that fills a phone's screen, whose black ground runs under the bar with its light icons.
              if (AppShell.androidBar && !dialup && edges.top > 0 && !(!wide && _open != null && (_showing == 'voice' || _paneShowsCall)))
                PositionedDirectional(
                  key: const ValueKey('shell-status-bar'),
                  start: 0,
                  end: 0,
                  top: 0,
                  height: edges.top,
                  child: IgnorePointer(child: _sideTone(const _StatusStrip())),
                ),
              // The call's picture while its page is not on the screen (GMFB-64, lib/ui/call_float.dart): over the list
              // and the pane, under a call ringing.
              Positioned.fill(child: CallFloatLayer(onOpen: openCall)),
              // A group calling (lib/voice): over everything, until joined or put away.
              const PositionedDirectional(start: 0, end: 0, top: 0, child: RingCard()),
              // A friend's invite into a circle, or a circle's link opened from outside the app: said over everything
              // as it comes, with Join and Not now (lib/ui/circles/circle_invite_card.dart); it gives way to a call.
              // Someone new, asked into the alpha testers' circle: a strip across the whole top, once
              // (lib/ui/circles/alpha_invite.dart); under a call ringing and a friend's invite, which it gives way to.
              const PositionedDirectional(start: 0, end: 0, top: 0, child: AlphaInviteBanner()),
              const PositionedDirectional(start: 0, end: 0, top: 0, child: CircleInviteBanner()),
              // The quick switcher (KeyCommand.quickSwitch): it takes no room here and draws over everything while up.
              PositionedDirectional(
                start: 0,
                top: 0,
                width: 0,
                height: 0,
                child: GlacierCommandPalette(
                  key: const ValueKey('quick-switcher'),
                  open: _switcher,
                  onOpenChange: (v) => setState(() => _switcher = v),
                  // Its keys are Settings' to change (lib/keys.dart), not the kit's own Cmd+K.
                  shortcut: false,
                  placeholder: 'Jump to a conversation or a place…'.t,
                  emptyLabel: const Tr('Nothing by that name'),
                  commands: _switcher ? _switchCommands() : const [],
                  onRun: _runSwitch,
                ),
              ),
            ]),
          ),
          ),
        ),
      );
    });
  }
}

/// Something shown in the aside at the window's end beside what the pane shows (AppShellState.openAside): a thread
/// (lib/ui/thread_aside.dart; Matt, 2026-12-02: "make threads have an aside when clicking on them to view them"), in
/// the place a circle's members have. [builder] is given what puts it away, for its own cross.
@immutable
class ShellAside {
  const ShellAside({required this.id, required this.builder});

  /// What it is, told apart from any other: asking for the same again changes nothing, and [AppShell.asideOf] says it.
  final String id;
  final Widget Function(BuildContext context, VoidCallback close) builder;

  /// How wide the pane must be for the aside to stand beside what it shows. In a narrower one (a small window, the
  /// pane of a folding phone opened out) it stands in the page's place, with its cross back to it.
  static const besideAt = 600.0;

  /// How wide it is beside a page in a pane [pane] wide.
  static double widthIn(double pane) => (pane * 0.4).clamp(least, 420.0);

  /// The narrowest it is made, and dragged (AppShell.threadWidthAt): a reply's line is still read in it.
  static const least = 300.0;
}

/// What the frame tells the pages under it, and tells again only when one of these changes: found by [AppShell]'s
/// static lookups.
class _ShellScope extends InheritedWidget {
  const _ShellScope({required this.shell, required this.wide, required this.rail, this.panel = false, required this.docked, required this.thread, this.showing, this.aside, this.rings = 5, required super.child});

  /// What is in the aside at the window's end, by its [ShellAside.id]; null with nothing there (the members are not
  /// said here).
  final String? aside;

  /// How many rings the pill stood up has, its circle's face among them: what a list leaves room for under it.
  final int rings;

  /// What else is open in the pane, by its name ([AppShell.show]'s `showing`): a Signal or Telegram chat is
  /// `inbox:<network>:<chat>`.
  final String? showing;
  final AppShellState shell;
  final bool wide;
  final bool rail;

  /// Your profile panel is laid over the list's foot (ProfilePanel): a list leaves its room ([AppShell.pillRoom]).
  final bool panel;
  final bool docked;
  final int? thread;

  @override
  bool updateShouldNotify(_ShellScope old) => old.wide != wide || old.rail != rail || old.panel != panel || old.docked != docked || old.thread != thread || old.showing != showing || old.aside != aside || old.rings != rings;
}

/// A page open in the pane: it draws its way back only while the list is not beside it.
class _PanePage extends StatelessWidget {
  const _PanePage({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => PaneRoot(isBeside: AppShell.wideOf(context), child: child);
}

/// Under every page in the pane. Beside the list it is what the pane says with nothing open; over the list it is
/// nothing at all, and the list is seen through it.
class _Base extends StatelessWidget {
  const _Base();

  @override
  Widget build(BuildContext context) {
    if (!AppShell.wideOf(context)) return const SizedBox.expand();
    final own = AppShell.maybeOf(context)?.widget.nothing;
    // The TL;DR dashboard in its place, where the person turned it on with the switch under its words
    // (lib/ui/tldr_dashboard.dart).
    return TldrPane(nothing: own != null ? own(context) : const _Nothing());
  }
}

/// The pane before a conversation is chosen.
class _Nothing extends StatelessWidget {
  const _Nothing();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    // Dial-Up: with no window open there, the pane is the window's own silver and its words the window's ink; it was
    // the era's teal desktop, which Matt took out with the strip of it beside the list (2026-11-17: "use the normal
    // window colour").
    final dialup = isBevelChrome(t);
    final ink = dialup ? DialupColors.of(t).onChrome : null;
    // The logo as wide as a phone's loading page has it on this screen (lib/ui/launch_gate.dart). That page is the
    // whole window, and in here the screen is the pane's own share of it (_sized), so the window itself is asked: in
    // any window wide enough to have a pane it is the splash's widest, 340.
    final view = View.maybeOf(context);
    final across = view == null ? MediaQuery.sizeOf(context).width : view.physicalSize.width / view.devicePixelRatio;
    return ColoredBox(
      color: dialup ? DialupColors.of(t).chrome : t.color('glacier-bg'),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(t.space(6)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // In the page's ink, as the loading page has it, and the words as close under it as a computer's splash
            // has its own.
            PaneLogo(width: PhoneSplash.logoWidth(across), color: ink ?? t.color('app-ink')),
            SizedBox(height: t.space(2)),
            // The Circles tab lists circles, not conversations: it says so.
            ValueListenableBuilder(
              valueListenable: ConversationsScreen.shownTab,
              builder: (context, tab, _) {
                final circles = tab == ConversationsScreen.circlesTab;
                return Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(circles ? 'Choose a circle' : 'Choose a conversation', textAlign: TextAlign.center, style: pageText(t, t.fontSize('lg'), weight: dialup ? 'bold' : 'semibold', color: ink ?? t.color('app-ink-2'))),
                  SizedBox(height: t.space(1)),
                  Text(circles ? 'Or start one with + under the list.' : 'Or start a new chat from the bar under the list.', textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), color: ink ?? t.color('app-ink-3'))),
                ]);
              },
            ),
            // The TL;DR dashboard's switch (Matt, 2026-12-08: "have a switch on it that says "Enable TL;DR
            // Dashboard""): turned on, the dashboard is the pane in place of all this.
            SizedBox(height: t.space(5)),
            TldrSwitch(ink: ink),
          ]),
        ),
      ),
    );
  }
}

/// The logo in the pane before anything is chosen: the loading page's (lib/art/loading_logo.dart), as wide as the
/// loading page has it and, as there, by itself in the page's ink (Matt, 2026-11-28: "Make the uplink logo on the
/// "choose a conversation" the animated version and make it the same size as it is on the loading page"), and
/// standing, the film's first frame (the same day: "make the logo on this section static"). It was the still mark
/// on its black tile, 56 across; on a computer, the ghost the mark used to be, 40.
///
/// [width] is the loading page's own: a phone's [PhoneSplash.logoWidth] of the window, a computer's splash's
/// (lib/desktop/ui/launch_splash.dart). A pane with less room than that, across or down, has the logo as large as
/// fits and never cut: it takes its place in the pane's column as a [Flexible], and what the words under it leave
/// is what it has. In a window only just wide the pane has 271 across for it, and a small phone held on its side
/// about 250 down.
class PaneLogo extends StatelessWidget {
  const PaneLogo({super.key, required this.width, required this.color});

  /// How wide it is where the pane has the room.
  final double width;

  /// What it is drawn in: the page's ink.
  final Color color;

  @override
  Widget build(BuildContext context) => Flexible(
        child: FittedBox(fit: BoxFit.scaleDown, child: LoadingLogo(key: const ValueKey('pane-logo'), width: width, color: color, turning: false)),
      );
}

/// Dial-Up's list beside a pane in the era's raised window border, two rings of light and shade round all of it, the
/// shade down its right where the pane begins (Bevel's own painter). Always in the tree, drawing nothing where [on] is
/// false (every other look, a phone's narrow screen), so the list keeps its place, and what is open in it, as the
/// window changes.
class _SideFrame extends StatelessWidget {
  const _SideFrame({required this.on, required this.child});
  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final edge = on ? Bevel.edgeOf(context) : 0.0;
    return CustomPaint(
      painter: on ? BevelPainter(colors: DialupColors.of(context.tokens), style: BevelStyle.raised, face: DialupColors.of(context.tokens).chrome, ring: Bevel.ringOf(context)) : null,
      child: Padding(padding: EdgeInsets.all(edge), child: child),
    );
  }
}

/// The strip under Android's status bar (AppShell.androidBar): the tone it is drawn in, the list's under Uplink's own
/// look, a hairline of the list's rule along its foot, and the bar's icons light on it where it is dark and dark where
/// it is light, whatever is under it.
class _StatusStrip extends StatelessWidget {
  const _StatusStrip();

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.color('glacier-bg');
    final dark = color.computeLuminance() < 0.4;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      ),
      child: ColoredBox(
        key: const ValueKey('shell-status-strip'),
        color: color,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(key: const ValueKey('shell-status-rule'), height: 1, width: double.infinity, child: ColoredBox(color: context.tokens.color('app-rule'))),
        ),
      ),
    );
  }
}

/// Under your profile panel: the side's tone, clear at its top and eased to the whole of it where the panel's face
/// begins, then [solid] of it down to the window's foot, so what scrolls behind the panel fades out on its way there.
class _ProfileFade extends StatelessWidget {
  const _ProfileFade({required this.solid});
  final double solid;

  @override
  Widget build(BuildContext context) {
    final ground = context.tokens.color('glacier-bg');
    return Column(children: [
      Expanded(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              // Eased, not straight: no hard line where the fade starts.
              colors: [for (final a in const [0.0, 0.18, 0.5, 0.82, 1.0]) ground.withValues(alpha: ground.a * a)],
              stops: const [0.0, 0.3, 0.6, 0.85, 1.0],
            ),
          ),
          child: const SizedBox.expand(),
        ),
      ),
      SizedBox(height: math.max(0.0, solid), child: ColoredBox(color: ground, child: const SizedBox.expand())),
    ]);
  }
}
