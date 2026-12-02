import 'inbox.dart';

/// A chat's messages told apart (Matt, 2026-12-02: "support threads from other app integrations like slack"): the
/// chat's own, and each thread's replies under the message it hangs from ([InboxMessage.thread]). Slack and Google
/// Chat keep a thread's replies off the channel; here they are off the chat too, in the thread's aside
/// (lib/ui/inbox_thread.dart), with a line under the message saying how many and who wrote last.
///
/// Nothing is ever left out of both: a reply whose thread's first message is not held (it is further back than what
/// has been brought down, or was deleted) stays in the chat, quoting what it answers as it did before there were
/// threads here, and is counted among [strays].
class InboxThreads {
  InboxThreads._(this.timeline, this._replies, this.strays);

  /// [messages] in the order they are shown in, oldest first.
  factory InboxThreads.of(List<InboxMessage> messages) {
    final held = {for (final m in messages) m.id};
    final timeline = <InboxMessage>[];
    final replies = <String, List<InboxMessage>>{};
    final strays = <String>{};
    for (final m in messages) {
      final root = m.thread;
      // Its own thread, or none: the chat's.
      if (root == null || root.isEmpty || root == m.id) {
        timeline.add(m);
      } else if (!held.contains(root)) {
        timeline.add(m);
        strays.add(m.id);
      } else {
        replies.putIfAbsent(root, () => []).add(m);
      }
    }
    // A reply to a reply (a network whose threads have threads): no thread hangs from a message that is itself off
    // the chat, so its replies join the thread it is in. Followed up until a message of the chat, with a guard
    // against two that name each other.
    final inChat = {for (final m in timeline) m.id};
    final by = {for (final m in messages) m.id: m};
    for (final root in replies.keys.toList()) {
      if (inChat.contains(root)) continue;
      var top = root;
      final seen = <String>{};
      while (!inChat.contains(top) && seen.add(top)) {
        final up = by[top]?.thread;
        if (up == null || !held.contains(up)) break;
        top = up;
      }
      final moved = replies.remove(root)!;
      if (inChat.contains(top)) {
        replies.putIfAbsent(top, () => []).addAll(moved);
      } else {
        // Nothing of the chat above them (they name each other): back in the chat.
        timeline.addAll(moved);
        strays.addAll(moved.map((m) => m.id));
      }
    }
    int byDate(InboxMessage a, InboxMessage b) => a.date.compareTo(b.date);
    for (final list in replies.values) {
      list.sort(byDate);
    }
    if (strays.isNotEmpty) timeline.sort(byDate);
    return InboxThreads._(timeline, replies, strays);
  }

  /// The chat itself, oldest first: every message but those shown in a thread.
  final List<InboxMessage> timeline;
  final Map<String, List<InboxMessage>> _replies;

  /// Replies shown in the chat because the message their thread hangs from is not held, by their ids.
  final Set<String> strays;

  /// Whether any message here is in a thread.
  bool get any => _replies.isNotEmpty;

  /// The replies in the thread that hangs from [root], oldest first; none where it has no thread.
  List<InboxMessage> repliesOf(String root) => _replies[root] ?? const [];

  /// How many are in [root]'s thread and the newest of them, for the line under it; null where it has none.
  ({int count, InboxMessage last})? lineOf(String root) {
    final list = _replies[root];
    return list == null || list.isEmpty ? null : (count: list.length, last: list.last);
  }

  /// The messages threads hang from, by id.
  Iterable<String> get roots => _replies.keys;
}
