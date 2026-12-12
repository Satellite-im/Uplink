/// What a circle's list draws (circle_list.dart): the circle, its spaces as they stand (kind, unread, who is in voice,
/// how many files), which is open, and what to do when one is pressed or something is asked for. The circle's screen
/// (circle_screen.dart) builds it from Circles and Voice; a test or a picture can build one by hand.
///
/// A circle was once drawn in any of ten layouts; it now always shows its list (Matt, 2026-11-17: "Lets remove the
/// other views and focus on the list view / layout it's the most practical of them all so far").
library;

import 'package:flutter/widgets.dart';

import '../../art/app_icon.dart';
import '../../circles/blend.dart' show SpaceBlend;
import '../../circles/circle.dart';
import '../../voice/channels.dart' show SpaceThreadEntry;
import '../../voice/voice.dart';
import 'circle_face.dart';

/// How many of a space's threads its row in the circle's list shows ([CircleSpaceView.listedThreads]).
const circleThreadsListed = 3;

/// One space of a circle as its list draws it.
@immutable
class CircleSpaceView {
  const CircleSpaceView({
    required this.space,
    required this.channel,
    this.unread = 0,
    this.mentions = 0,
    this.lastMessage,
    this.lastAt,
    this.inVoice = const [],
    this.people = const [],
    this.here = false,
    this.files,
    this.music,
    this.listening,
    this.blendOut = false,
    this.threads = const [],
  });

  /// Its entry in the circle's list (name, kind, place, section) and itself as a space (rooms, chat, call).
  final CircleSpace space;
  final VoiceChannel channel;

  /// How many messages from others came after this device last read it.
  final int unread;

  /// How many of those mention this device: an "@" on its mark.
  final int mentions;

  /// Its newest message as a line ("Maya: see you at eight"), and when; null where it has none.
  final String? lastMessage;
  final DateTime? lastAt;

  /// The names of who is in its call now (a voice space's), this device among them as "You" while it is in it.
  final List<String> inVoice;

  /// The same people one by one, each with who they are, for the faces and names listed under the space (Matt,
  /// 2026-11-24: "show a list of connected users in the sidebar under the voice space with profile pictures and names
  /// like discord does"). Empty where only the names are known.
  final List<CircleVoicePerson> people;

  /// This device is in its call.
  final bool here;

  /// Its call is a stage (GMFB-29: "some people speak, many listen, with a listener count"): how many of those in it
  /// listen, said in a line over their names. Null where it is not a stage.
  final int? listening;

  /// How many files a Files space holds, where its list has been read on this device; null where not (or another kind).
  final int? files;

  /// The song played to its call through Spotify (lib/voice/spotify.dart), and its cover where this device is in the call
  /// and so knows it: a row of its own under those in the call. Null for none.
  final ({String song, String? cover})? music;

  String get seed => space.seed;
  String get name => space.name;
  SpaceKind get kind => space.kind;
  String? get section => space.section;

  /// Anyone is in its call now.
  bool get live => inVoice.isNotEmpty;

  /// A blend: shared with at least one other circle (lib/circles/blend.dart), marked with three circles of light. A
  /// space only opened to blend, with no other circle in it yet, is drawn as its kind (Matt, 2026-11-29).
  bool get blend => space.isBlended;

  /// A blend this circle was taken out of, or that ended: its row says so, since nothing reaches it any more.
  final bool blendOut;

  /// Its threads, newest first, each a row under it (GMFB-102, as Discord lists a channel's).
  final List<SpaceThreadEntry> threads;

  /// The few of [threads] drawn under it in the circle's list: the [circleThreadsListed] most lately replied to,
  /// newest first (Matt, 2026-12-10: "threads show way too many threads on circles, instead make it just show the top
  /// 3 most recently interacted with threads in the sidebar on circles spaces"). The rest stay in the space's chat.
  List<SpaceThreadEntry> get listedThreads => (threads.toList()..sort((a, b) => b.lastAt.compareTo(a.lastAt))).take(circleThreadsListed).toList();

  /// All of it that comes of what is written in it and of its being read.
  List<Object?> get said => [unread, mentions, lastMessage, lastAt, for (final th in threads) ...[th.root, th.count, th.lastAt]];

  /// Its kind's mark (headphones, a speech bubble, a folder).
  LucideIcon get icon => spaceKindIcon(kind);
}

/// Someone in a space's call, as the circle's list draws them under the space: who they are on the relay ([id], `me`
/// for this device), and the name to show.
@immutable
class CircleVoicePerson {
  const CircleVoicePerson({required this.id, required this.name, this.camera = false, this.screen = false});
  final String id;
  final String name;

  /// Their camera is on in the call, or they share their screen there (GMFB-66: "show what users are streaming and or
  /// sharing video"): a small mark after their name.
  final bool camera, screen;

  bool get me => id == 'me';
}

/// A heading of a circle's list and the spaces under it.
@immutable
class CircleSection {
  const CircleSection(this.name, this.spaces);

  /// Null for the spaces under no heading, which come first.
  final String? name;
  final List<CircleSpaceView> spaces;
}

/// Everything a circle's list is drawn from.
@immutable
class CircleView {
  const CircleView({
    required this.circle,
    required this.spaces,
    required this.onOpen,
    required this.onNewSpace,
    required this.onSettings,
    required this.onInvite,
    required this.onBack,
    required this.onMenu,
    this.selected,
    this.wide = false,
    this.canEdit = false,
    this.online = 0,
    this.drawnFor,
    this.onSpaceMenu,
    this.onThread,
    this.onPlaceSpace,
    this.onMoveGrouping,
    this.onGroupingMenu,
    this.onListMenu,
  });

  final Circle circle;

  /// Its spaces in their order.
  final List<CircleSpaceView> spaces;

  /// The seed of the space open in the pane beside it, or null (always null on a phone, where the space is over it).
  final String? selected;

  /// Drawn as a sidebar beside the pane (a computer, an unfolded Fold), else as the whole page (a phone).
  final bool wide;

  /// This device may change the circle: add spaces, rename, arrange, settings.
  final bool canEdit;

  /// How many are in the circle's room now, this device among them.
  final int online;

  /// What all of this was made for, the same for two views that differ only in what was said in the spaces
  /// ([CircleSpaceView.said]): the list then draws again only the rows of those. Null where nothing says so, and every
  /// row is drawn again.
  final Object? drawnFor;

  /// A space pressed: opened in the pane beside, or over the page on a phone.
  final void Function(CircleSpaceView space) onOpen;

  /// A space held or pressed with the other button: its menu (rename, kind, section, remove); null where none.
  final void Function(CircleSpaceView space)? onSpaceMenu;

  /// One of a space's threads pressed (GMFB-102): the space opened with that thread beside it, or as its page.
  final void Function(CircleSpaceView space, SpaceThreadEntry thread)? onThread;

  /// A space dragged into a grouping (null: none), before the space [before] or at the grouping's end (GMFB-139);
  /// null where this device may not arrange the circle.
  final void Function(String seed, String? grouping, {String? before})? onPlaceSpace;

  /// A grouping dragged to [index] among the groupings (GMFB-139).
  final void Function(String name, int index)? onMoveGrouping;

  /// A grouping's heading held or pressed with the other button: its menu (a new space in it, rename, remove).
  final void Function(String name)? onGroupingMenu;

  /// The list pressed with the other button where there is no space: New space, New grouping (GMFB-139).
  final VoidCallback? onListMenu;

  /// A new space asked for, under [section] where it was asked for under one.
  final void Function({String? section}) onNewSpace;

  /// The circle's settings (name, colour, icon, picture, admins).
  final VoidCallback onSettings;

  /// Invite people: friends, the link.
  final VoidCallback onInvite;

  /// Back to the conversations.
  final VoidCallback onBack;

  /// The circle's own menu (invite, settings, leave).
  final VoidCallback onMenu;

  /// Its spaces under their groupings, in the groupings' order ([Circle.groupings]), a grouping with no space in it yet
  /// too (GMFB-139); those under none first, where there are any.
  List<CircleSection> get sections {
    final order = <String>[...circle.groupings];
    for (final s in spaces) {
      final g = s.section;
      if (g != null && !order.contains(g)) order.add(g);
    }
    return [
      if (spaces.any((s) => s.section == null)) CircleSection(null, [for (final s in spaces) if (s.section == null) s]),
      for (final name in order) CircleSection(name, [for (final s in spaces) if (s.section == name) s]),
    ];
  }

  /// Every message unread in it.
  int get unread => spaces.fold(0, (n, s) => n + s.unread);

  /// Its spaces with anyone in their calls.
  List<CircleSpaceView> get live => [for (final s in spaces) if (s.live) s];

  /// The space that is [selected], where it is one of these.
  CircleSpaceView? get open => spaces.where((s) => s.seed == selected).firstOrNull;
}
