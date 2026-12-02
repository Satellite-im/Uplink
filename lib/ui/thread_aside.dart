/// A thread beside its chat (Matt, 2026-12-02: "make threads have an aside when clicking on them to view them, and
/// support threads from other app integrations like slack"): what a space's threads (lib/ui/space_thread.dart) and
/// another network's (lib/ui/inbox_thread.dart) share.
///
/// - [ThreadLine]: "3 replies · Sam, 2m" under the message a thread hangs from, pressed to open it.
/// - [ThreadAside]: the thread's frame, a head with its chat's name and a cross over what it shows.
/// - [threadPlaceOf]: where a thread opens. In a wide window it is the aside at the window's end, the whole height
///   of the window, where a circle's members are shown too (AppShellState.openAside); on a phone it is a page of its
///   own; and with no shell around the chat (the web's own frame, a test of one screen) a panel beside the chat
///   ([BesideThread]).
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_type.dart';
import 'common.dart';
import 'shell.dart';

/// Where a thread opened from a chat is shown.
enum ThreadPlace {
  /// In the aside at the window's end (the shell's).
  aside,

  /// In a panel beside the chat, the chat's own: there is no shell to hold an aside.
  beside,

  /// As a page of its own, over the chat.
  page,
}

/// Where a thread opened from the chat at [context] goes. The chat asking is built again when that changes.
///
/// The shell's aside is beside the page the pane shows, so it is for a chat that is that page (PaneRoot is round it).
/// A chat anywhere else in a wide window (with no shell, or on a page laid over the pane's) has the thread in a panel
/// of its own.
ThreadPlace threadPlaceOf(BuildContext context) {
  final shell = AppShell.maybeOf(context);
  final wide = shell != null ? AppShell.wideOf(context) : MediaQuery.sizeOf(context).width >= AppShell.wideAt;
  if (!wide) return ThreadPlace.page;
  return shell != null && context.getInheritedWidgetOfExactType<PaneRoot>() != null ? ThreadPlace.aside : ThreadPlace.beside;
}

/// "3 replies · Sam, 2m": under a message whose thread has any, pressed to open it.
class ThreadLine extends StatelessWidget {
  const ThreadLine({super.key, required this.count, required this.who, required this.at, required this.onOpen, this.indent = 0, this.open = false, this.end = false});
  final int count;

  /// Who wrote its newest reply, and when.
  final String who;
  final DateTime at;
  final VoidCallback onOpen;

  /// Where it starts, to line up with the message's words.
  final double indent;

  /// Its thread is the one open beside the chat: drawn held down, so the eye finds which message the aside is of.
  final bool open;

  /// At the line's end, not its start: under this person's own bubble, which is at that side.
  final bool end;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: end ? 0 : indent, end: end ? indent : 0, top: t.space(1), bottom: t.space(1)),
      child: Align(
        alignment: end ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: GlacierPressable(
          onPressed: onOpen,
          semanticLabel: 'Open the thread, ${count == 1 ? '1 reply' : '$count replies'}',
          builder: (context, state) => Container(
            padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: t.space(1)),
            decoration: BoxDecoration(
              color: t.color(open || state.pressed || state.hovered ? 'app-paper-3' : 'app-paper-2'),
              borderRadius: BorderRadius.circular(t.radius('md')),
              border: open ? Border.all(color: t.color('app-accent'), width: 1) : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AppIcon(Lucide.messageSquare, size: 14, color: t.color('app-accent')),
              SizedBox(width: t.space(1)),
              Text(count == 1 ? '1 reply' : '$count replies', style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-accent'))),
              SizedBox(width: t.space(2)),
              Flexible(child: Text('$who · ${ago(at)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// How long ago [d] was, shortly: "now", "5m", "3h", "2d", or the day.
String ago(DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final s = n.difference(d);
  if (s.inMinutes < 1) return 'now';
  if (s.inHours < 1) return '${s.inMinutes}m';
  if (s.inDays < 1) return '${s.inHours}h';
  if (s.inDays < 7) return '${s.inDays}d';
  return dayHeading(d, n);
}

/// "2 replies" and a rule across: between the message a thread hangs from and its replies.
class ThreadCount extends StatelessWidget {
  const ThreadCount(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.space(3)),
      child: Row(children: [
        Text(count == 0 ? 'No replies yet' : (count == 1 ? '1 reply' : '$count replies'), style: pageText(t, t.fontSize('xs'), weight: 'bold', color: t.color('app-ink-3'))),
        SizedBox(width: t.space(2)),
        Expanded(child: Container(height: t.len('glacier-hairline'), color: t.color('app-rule'))),
      ]),
    );
  }
}

/// A thread's frame beside its chat: a head with "Thread", the chat's name and a cross that puts it away, over what
/// the thread shows ([child]: its first message, its replies and a box to reply in).
class ThreadAside extends StatelessWidget {
  const ThreadAside({super.key, required this.chat, required this.onClose, required this.child});

  /// The chat the thread is in, by its name: said beside "Thread".
  final String chat;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      container: true,
      label: 'Thread',
      child: ColoredBox(
        color: t.color('glacier-bg'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            // Clear of what is cut into the screen's top, where it reaches it (the aside is as tall as the window).
            padding: EdgeInsetsDirectional.fromSTEB(t.space(4), MediaQuery.paddingOf(context).top + t.space(2), t.space(1), t.space(2)),
            child: Row(children: [
              AppIcon(Lucide.messageSquare, size: 16, color: t.color('app-ink-3')),
              SizedBox(width: t.space(2)),
              Text('Thread', style: pageText(t, t.fontSize('md'), weight: 'semibold', color: t.color('app-ink'))),
              SizedBox(width: t.space(2)),
              Expanded(child: Text(chat, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')))),
              IconTap(key: const ValueKey('thread-panel-close'), icon: Lucide.x, label: 'Close the thread', onPressed: onClose),
            ]),
          ),
          Container(height: t.len('glacier-hairline'), color: t.color('app-rule')),
          Expanded(child: child),
        ]),
      ),
    );
  }
}

/// A chat with its thread beside it where there is no shell to hold an aside ([ThreadPlace.beside]): the panel at the
/// chat's right, or in the chat's place where the two have no room side by side. The chat alone with no [panel].
class BesideThread extends StatelessWidget {
  const BesideThread({super.key, required this.chat, this.panel});
  final Widget chat;
  final Widget? panel;

  @override
  Widget build(BuildContext context) {
    final panel = this.panel;
    if (panel == null) return chat;
    final t = context.tokens;
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < ShellAside.besideAt) return panel;
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: chat),
        Container(width: t.len('glacier-hairline'), color: t.color('app-rule')),
        SizedBox(width: ShellAside.widthIn(box.maxWidth), child: panel),
      ]);
    });
  }
}
