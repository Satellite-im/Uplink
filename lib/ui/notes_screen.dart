/// Notes: one Markdown note, written in Ghost.md's editor (packages/uplink_notes) and the same on every device of the
/// account (lib/notes/notes_doc.dart). Opened where Notes to self opened as a conversation (lib/notes_to_self.dart): the
/// first time, what was written there is folded into the note; the conversation itself stays, behind the header's
/// Earlier notes, with its pictures and files.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:uplink_notes/uplink_notes.dart';

import '../analytics/analytics.dart';
import '../art/lucide.g.dart';
import '../l10n/words.dart';
import '../notes/notes_doc.dart';
import '../notes_to_self.dart';
import '../sms.dart';
import 'common.dart';
import 'thread.dart';
import 'window_title.dart';

/// The page a conversation opens on: Notes for Notes to self, where the note is kept here ([NotesDoc.ready]); the
/// conversation itself for anyone else, and for Notes to self on a computer that follows its phone.
Widget conversationPage({Key? key, required int thread, required List<Person> people, String? draft}) =>
    people.length == 1 && isNotes(people.first.address) && NotesDoc.ready
        ? NotesScreen(key: key, thread: thread, people: people)
        : ThreadScreen(key: key, thread: thread, people: people, draft: draft);

class NotesScreen extends StatefulWidget implements UsagePage {
  const NotesScreen({super.key, required this.thread, required this.people, this.doc});

  /// The Notes to self conversation, which the note began as.
  final int thread;
  final List<Person> people;

  /// The note; the app's own where none is given.
  final NotesDoc? doc;

  @override
  String get usagePage => 'notes';

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> with WidgetsBindingObserver {
  late final NotesDoc _doc = widget.doc ?? NotesDoc.instance;

  /// Whether the conversation the note began as has anything in it: Earlier notes is offered only then.
  bool _earlier = false;

  /// Until what was written in the conversation is folded in, the note is not written in: words typed first would
  /// begin the note without it.
  bool _folding = true;

  final _page = GlobalKey<NotePageState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _doc.addListener(_changed);
    unawaited(_foldEarlier());
  }

  /// What was written in the conversation, folded into the note where it has nothing yet.
  Future<void> _foldEarlier() async {
    List<Message> messages;
    try {
      messages = await Sms.instance.messages(widget.thread, limit: 5000);
    } catch (_) {
      if (mounted) setState(() => _folding = false);
      return;
    }
    if (!mounted) return;
    final written = [
      for (final m in messages.reversed)
        if (m.notice == null) (body: m.body, at: m.date.millisecondsSinceEpoch),
    ];
    setState(() {
      _earlier = written.isNotEmpty;
      _folding = false;
    });
    _doc.fold(written);
  }

  /// The note changed (merged with another device's, or folded): into the editor at once, not at the next frame, so a
  /// letter typed in between is typed into it and not over it.
  void _changed() {
    if (!mounted) return;
    _page.currentState?.show(_doc.text);
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _doc.flush();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _doc.removeListener(_changed);
    _doc.flush();
    super.dispose();
  }

  void _openEarlier() => push<void>(context, (_) => ThreadScreen(thread: widget.thread, people: widget.people, earlier: true));

  @override
  Widget build(BuildContext context) {
    const title = 'Notes';
    return WindowTitle(
      name: title.t,
      child: GhostPage(
        title: title,
        back: true,
        rule: true,
        actions: [
          if (_earlier) IconTap(key: const ValueKey('notes-earlier'), icon: Lucide.history, label: 'Earlier notes', onPressed: _openEarlier),
        ],
        body: NotePage(
          key: _page,
          text: _doc.text,
          readOnly: _folding,
          onChange: _doc.edited,
          onOpenLink: (url) => unawaited(Sms.instance.openLink(url)),
          placeholder: 'Write anything. It is kept on all your devices.'.t,
          words: editorWords,
        ),
      ),
    );
  }
}

/// The editor's own words (packages/uplink_notes, `notePagePhrases`) in this language: those the Notes page can show
/// or speak. A `$` is where a name or a reason goes. Anything else the editor says is left in English.
String editorWords(String english) => switch (english) {
  'Format' => 'Format'.t,
  'Bold' => 'Bold'.t,
  'Strong words' => 'Strong words'.t,
  'Italic' => 'Italic'.t,
  'A slant' => 'A slant'.t,
  'Heading' => 'Heading'.t,
  'A title for a section' => 'A title for a section'.t,
  'List' => 'List'.t,
  'Bullets' => 'Bullets'.t,
  'To-do' => 'To-do'.t,
  'A box to tick' => 'A box to tick'.t,
  'Link' => 'Link'.t,
  'To a page or a note' => 'To a page or a note'.t,
  'Selection deleted' => 'Selection deleted'.t,
  'Note' => 'Note'.t,
  'Formula' => 'Formula'.t,
  'This formula could not be drawn: \$' => 'This formula could not be drawn: \$'.t,
  'Footnote \$' => 'Footnote \$'.t,
  'Nothing written under [^\$] yet.' => 'Nothing written under [^\$] yet.'.t,
  'front matter' => 'front matter'.t,
  _ => english,
};
