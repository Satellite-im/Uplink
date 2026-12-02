/// A thread in a space's chat (GMFB-36, from the Uplink gap review: forums and threads were promised in Uplink #1434):
/// replies to one message kept off the chat, with a line under the message saying how many and who wrote last. It opens
/// in the aside at the window's end in a wide window and as a page of its own on a phone (lib/ui/thread_aside.dart;
/// Matt, 2026-12-02: "make threads have an aside when clicking on them to view them").
///
/// A reply in a thread is a message like any other, with `th` naming the message it hangs from (lib/voice/hangout.dart)
/// and that message quoted, so a build from before shows it in the chat as a reply. In the thread it is drawn as the
/// chat draws a message (SpaceLine, lib/ui/hangout_screen.dart): its files, reactions, mentions and edits with it.
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart';
import '../circles/circles.dart' show Circles;
import '../files/files_store.dart' show FilesStore;
import '../voice/hangout.dart';
import 'common.dart';
import 'composer_box.dart' show composerFootPadding;
import 'hangout_screen.dart' show SpaceComposer, SpaceComposerState, SpaceGoing, SpaceLine;
import 'shell.dart' show ShellAside;
import 'thread_aside.dart';

export 'thread_aside.dart' show ThreadLine, ago;

/// Opens [root]'s thread in [room] as a page of its own. [write]: opened to reply in, so its box has the keys.
/// [uploads], [circles]: the chat's own where it was given any (a test's), the app's otherwise.
Future<void> openThread(BuildContext context, HangoutRoom room, HangoutMessage root, {bool write = false, ChatUploads? uploads, Circles? circles}) =>
    push(context, (_) => SpaceThreadScreen(room: room, root: root, write: write, uploads: uploads, circles: circles));

/// What the thread of [room] that hangs from [root] is called in the shell's aside (ShellAside.id). With '' for
/// [root], what every thread of the room's starts with.
String spaceThreadAsideId(HangoutRoom room, String root) => 'space:${room.channel.seed}:$root';

/// A thread's page, on a phone: the message it hangs from, its replies, and a box to reply in ([SpaceThreadView]).
class SpaceThreadScreen extends StatelessWidget implements UsagePage {
  const SpaceThreadScreen({super.key, required this.room, required this.root, this.write = false, this.uploads, this.circles});
  final HangoutRoom room;
  final HangoutMessage root;
  final bool write;
  final ChatUploads? uploads;
  final Circles? circles;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'space/thread';

  @override
  Widget build(BuildContext context) =>
      GhostPage(title: 'Thread', subtitle: room.channel.name, body: SpaceThreadView(room: room, root: root, write: write, uploads: uploads, circles: circles));
}

/// A thread beside its chat where there is no shell to hold it in its aside (GMFB-36: "threads show as a side panel
/// with a reply count on the message"): the thread's frame ([ThreadAside]) over what its page has ([SpaceThreadView]).
class SpaceThreadPanel extends StatelessWidget {
  const SpaceThreadPanel({super.key, required this.room, required this.root, required this.onClose, this.write = false, this.uploads, this.circles});
  final HangoutRoom room;
  final HangoutMessage root;
  final VoidCallback onClose;
  final bool write;
  final ChatUploads? uploads;
  final Circles? circles;

  /// How wide a chat must be for the panel to stand beside it, and how wide it is there: the aside's own.
  static const besideAt = ShellAside.besideAt;
  static double widthIn(double width) => ShellAside.widthIn(width);

  @override
  Widget build(BuildContext context) => ThreadAside(
        chat: room.channel.name,
        onClose: onClose,
        child: SpaceThreadView(key: ValueKey('thread-${root.id}'), room: room, root: root, write: write, uploads: uploads, circles: circles),
      );
}

/// What a thread shows, in the aside or on its page: the message it hangs from, its replies, and the space's own
/// composer to reply in ([SpaceComposer]; Matt, 2026-12-02: "the threads compose should use the same one as the main
/// chat not this custom one"): files, stickers, voice messages, emoji and mentions go into the thread as words do.
class SpaceThreadView extends StatefulWidget {
  const SpaceThreadView({super.key, required this.room, required this.root, this.write = false, this.uploads, this.circles});
  final HangoutRoom room;
  final HangoutMessage root;

  /// Opened to reply in ("Reply in thread"): the box has the keys at once. Opened to read (its line pressed), it has
  /// them once it is pressed, so no keyboard comes up over a thread someone only meant to read.
  final bool write;

  /// What sends the thread's files up, and the circles whose roles say who may write: the chat's own ([HangoutChat]).
  final ChatUploads? uploads;
  final Circles? circles;

  @override
  State<SpaceThreadView> createState() => _SpaceThreadViewState();
}

class _SpaceThreadViewState extends State<SpaceThreadView> {
  /// The box the thread is replied in, the space's own.
  final _composer = GlobalKey<SpaceComposerState>();
  final _scroll = ScrollController();

  /// How many replies were here at the last look, those still on their way among them: one more, and the list follows
  /// it where it was at its foot.
  int _had = 0;

  ChatUploads get _uploads => widget.uploads ?? FilesStore.instance;

  /// The thread's replies with files still on their way up, oldest first.
  List<OutgoingMessage> get _going => [for (final o in widget.room.outgoing) if (o.thread == widget.root.id) o];

  @override
  void initState() {
    super.initState();
    _had = widget.room.threadOf(widget.root.id).length + _going.length;
    widget.room.addListener(_roomChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Its newest reply first: a thread is opened for what was said last.
      if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    widget.room.removeListener(_roomChanged);
    _scroll.dispose();
    super.dispose();
  }

  /// A reply came (or went): the list goes to its foot where it was there already, or where the reply is this
  /// person's own. Read further up, it stays where it is.
  void _roomChanged() {
    final replies = widget.room.threadOf(widget.root.id);
    final going = _going.length;
    final more = replies.length + going > _had;
    final mine = more && (going > 0 || replies.last.from == widget.room.me);
    _had = replies.length + going;
    // The reply being changed has gone: the box is its own again.
    final editing = _composer.currentState?.editing;
    if (editing != null && !replies.any((m) => m.id == editing.id)) _composer.currentState?.stopEditing();
    if (!more || !_scroll.hasClients) return;
    final atFoot = _scroll.position.maxScrollExtent - _scroll.position.pixels < 80;
    if (!atFoot && !mine) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final room = widget.room;
    return ListenableBuilder(
      listenable: room,
      builder: (context, _) {
        // The message as it is now (edited since), or as it was opened where it has gone.
        final root = room.messages.where((m) => m.id == widget.root.id).firstOrNull ?? widget.root;
        final replies = room.threadOf(root.id);
        final going = _going;
        final inset = MediaQuery.viewInsetsOf(context).bottom;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(3), t.space(3), t.space(3)),
              children: [
                // The message the thread hangs from: never deleted or changed from here, where it would take the
                // thread's place in the chat with it.
                SpaceLine(key: ValueKey('thread-root-${root.id}'), room: room, message: root),
                ThreadCount(replies.length),
                for (final (i, m) in replies.indexed)
                  SpaceLine(
                    key: ValueKey(m.id),
                    room: room,
                    message: m,
                    // A run from one person within five minutes is under one face and name, as in the chat.
                    first: i == 0 || replies[i - 1].from != m.from || m.at - replies[i - 1].at > 5 * 60 * 1000,
                    onDelete: () => room.delete(m),
                    onEdit: () => _composer.currentState?.edit(m),
                  ),
                // Replies with files still on their way up, under the rest as in the chat.
                for (final o in going) SpaceGoing(key: ValueKey('going-${o.id}'), room: room, message: o, uploads: _uploads, flat: true),
              ],
            ),
          ),
          Padding(
            // The chat's own foot (composerFootPadding), over the keyboard while it is up: on a phone the thread is a
            // page's body, which the page leaves under the keyboard.
            padding: composerFootPadding(t, bottom: inset > 0 ? inset : MediaQuery.paddingOf(context).bottom),
            child: SpaceComposer(key: _composer, room: room, thread: root.id, uploads: widget.uploads, circles: widget.circles, write: widget.write),
          ),
        ]);
      },
    );
  }
}
