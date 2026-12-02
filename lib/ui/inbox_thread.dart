/// A thread of a chat on another network (Matt, 2026-12-02: "support threads from other app integrations like
/// slack"): the replies Slack or Google Chat keeps under one message, off the chat here as they are there
/// (lib/inbox/threads.dart), shown where a space's thread is (lib/ui/thread_aside.dart): in the aside at the window's
/// end in a wide window, a page of its own on a phone. Each message is the line the chat draws (InboxLine), with its
/// files, reactions and edits; what is written in its box goes into the thread on the network itself.
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart' show UsagePage;
import '../inbox/inbox.dart';
import '../inbox/threads.dart';
import 'common.dart';
import 'composer_box.dart' show composerFootPadding;
import 'inbox_ui.dart';
import 'thread_aside.dart';

/// What the thread of [chatId] on [network] that hangs from [root] is called in the shell's aside (ShellAside.id).
/// With '' for [root], what every thread of the chat's starts with.
String inboxThreadAsideId(InboxNetwork network, String chatId, String root) => 'inbox:${network.id}:$chatId:$root';

/// Opens the thread that hangs from [root] as a page of its own. [chat] is the chat's name, said under "Thread".
Future<void> openInboxThread(BuildContext context, InboxNetwork network, String chatId, InboxMessage root, {required String chat, bool write = false}) =>
    push(context, (_) => InboxThreadScreen(network: network, chatId: chatId, root: root, chat: chat, write: write));

/// A network thread's page, on a phone ([InboxThreadView]).
class InboxThreadScreen extends StatelessWidget implements UsagePage {
  const InboxThreadScreen({super.key, required this.network, required this.chatId, required this.root, required this.chat, this.write = false});
  final InboxNetwork network;
  final String chatId;
  final InboxMessage root;
  final String chat;
  final bool write;

  /// What usage events call this page (lib/analytics): its chat's own name, and that it is a thread.
  @override
  String get usagePage => 'conversation/${network.id}/thread';

  @override
  Widget build(BuildContext context) => GhostPage(title: 'Thread', subtitle: chat, body: InboxThreadView(network: network, chatId: chatId, root: root, write: write));
}

/// A network thread beside its chat: the thread's frame ([ThreadAside]) over what its page has ([InboxThreadView]).
class InboxThreadPanel extends StatelessWidget {
  const InboxThreadPanel({super.key, required this.network, required this.chatId, required this.root, required this.chat, required this.onClose, this.write = false});
  final InboxNetwork network;
  final String chatId;
  final InboxMessage root;
  final String chat;
  final VoidCallback onClose;
  final bool write;

  @override
  Widget build(BuildContext context) => ThreadAside(
        chat: chat,
        onClose: onClose,
        child: InboxThreadView(key: ValueKey('thread-${root.id}'), network: network, chatId: chatId, root: root, write: write),
      );
}

/// What a network's thread shows: the message it hangs from, its replies, and the chat's own composer to reply in
/// ([InboxComposer]; Matt, 2026-12-02: "the threads compose should use the same one as the main chat not this custom
/// one").
class InboxThreadView extends StatefulWidget {
  const InboxThreadView({super.key, required this.network, required this.chatId, required this.root, this.write = false});
  final InboxNetwork network;
  final String chatId;

  /// The message the thread hangs from, as it was when the thread was opened: shown as the network holds it now
  /// where it still does.
  final InboxMessage root;

  /// Opened to reply in ("Reply in thread"): the box has the keys at once.
  final bool write;

  @override
  State<InboxThreadView> createState() => _InboxThreadViewState();
}

class _InboxThreadViewState extends State<InboxThreadView> {
  final _scroll = ScrollController();
  int _had = 0;

  InboxNetwork get _n => widget.network;

  /// The thread's replies, oldest first: those the chat keeps under the message ([InboxThreads]), or, where the
  /// message itself is not held (the thread was opened from one of its replies), every message that names it.
  List<InboxMessage> _replies() {
    final all = _n.shownMessages(widget.chatId);
    final under = InboxThreads.of(all).repliesOf(widget.root.id);
    if (under.isNotEmpty) return under;
    return [for (final m in all) if (m.thread == widget.root.id) m]..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  void initState() {
    super.initState();
    _had = _replies().length;
    _n.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Its newest reply first: a thread is opened for what was said last.
      if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    _n.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  /// A reply came: the list goes to its foot where it was there already, or where the reply is this account's own.
  void _changed() {
    final replies = _replies();
    final more = replies.length > _had;
    final mine = more && replies.last.mine;
    _had = replies.length;
    if (!more || !_scroll.hasClients) return;
    final atFoot = _scroll.position.maxScrollExtent - _scroll.position.pixels < 80;
    if (!atFoot && !mine) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    });
  }

  void _menu(InboxMessage m) => showInboxMessageMenu(
        context,
        _n,
        widget.chatId,
        m,
        // In the thread a reply is what its box sends: no line for it here.
        onDelete: (forEveryone) => _n.deleteMessage(widget.chatId, m.id, forEveryone: forEveryone),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: _n,
      builder: (context, _) {
        final all = _n.shownMessages(widget.chatId);
        // The message as the network holds it now (edited since, reacted to), or as the thread was opened.
        final root = all.where((m) => m.id == widget.root.id).firstOrNull ?? widget.root;
        final replies = _replies();
        final myId = all.where((m) => m.mine && m.senderId.isNotEmpty).firstOrNull?.senderId ?? '';
        // With one person, the one the network gives no name is the chat's.
        final chat = _n.chats.where((c) => c.id == widget.chatId).firstOrNull;
        final unnamed = chat == null || chat.group ? null : chat.title;
        final inset = MediaQuery.viewInsetsOf(context).bottom;
        Widget line(InboxMessage m, {required bool first}) => InboxLine(
              key: ValueKey(m.id),
              network: _n,
              chatId: widget.chatId,
              message: m,
              first: first,
              myId: myId,
              inThread: true,
              unnamed: unnamed,
              onMenu: () => _menu(m),
              onReact: (emoji) => inboxReact(context, _n, widget.chatId, m, emoji),
              onEditedTap: () => showInboxOriginal(context, _n, m),
            );
        String who(InboxMessage m) => m.mine ? 'me' : (m.senderId.isNotEmpty ? m.senderId : m.sender);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(3), t.space(3), t.space(3)),
              children: [
                line(root, first: true),
                ThreadCount(replies.length),
                for (final (i, m) in replies.indexed)
                  // A run from one person within five minutes is under one face and name, as in the chat.
                  line(m, first: i == 0 || who(replies[i - 1]) != who(m) || m.date.difference(replies[i - 1].date).inMinutes >= 5),
              ],
            ),
          ),
          if (_n.state == InboxState.ready)
            Padding(
              // The chat's own foot (composerFootPadding), over the keyboard while it is up: on a phone the thread is
              // a page's body, which the page leaves under the keyboard.
              padding: composerFootPadding(t, bottom: inset > 0 ? inset : MediaQuery.paddingOf(context).bottom),
              child: InboxComposer(network: _n, chatId: widget.chatId, title: chat?.title ?? _n.name, thread: root.id, write: widget.write),
            ),
        ]);
      },
    );
  }
}
