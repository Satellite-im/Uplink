/// A note's page: the editor over the whole of it, as Ghost.md's note screen draws one (lib/note/note_screen.dart),
/// with its Format bar (lib/note/format_bar.dart) above the keyboard on a phone and at the page's foot on a wide window.
///
/// The words are the page's own while it is open: it is told every change ([NotePage.onChange]), and words that change
/// from elsewhere (another device's edit, merged) are handed in through [NotePage.text], put into the editor as the
/// least change that makes them, so the caret and what is being typed stay where they are. Such words are not a
/// step of the page's undo: Cmd+Z takes back what was typed here, never another device's edit. A host that hears of
/// new words between frames hands them in at once ([NotePageState.show]), so a key pressed before the next build is
/// typed into them and not over them.
///
/// The words the page shows or says are English; [NotePage.words] is the host's translation of each, applied as
/// they are shown, and [notePagePhrases] lists every one that goes through it.
library;

import 'package:flutter/widgets.dart' hide Decoration;
import 'package:glacier/glacier.dart';

import '../editor/editor.dart';
import '../editor/editor_widget.dart';
import '../editor/items/items.dart';
import '../editor/marks/marks.dart';
import '../editor/media/links.dart';
import '../editor/tables/tables.dart';
import '../editor/view/editor_view.dart';
import '../note/format_bar.dart';
import '../note/note_editor.dart';

class NotePage extends StatefulWidget {
  const NotePage({super.key, required this.text, required this.onChange, this.onOpenLink, this.placeholder = 'Write something.', this.readOnly = false, this.topClear = 0, this.onView, this.words});

  /// The note's words. Changed from outside while the page is open, the editor is brought to them.
  final String text;

  /// Every change to the words, as they are typed.
  final ValueChanged<String> onChange;

  /// A link tapped in the note; none leaves a tap to the caret.
  final void Function(String url)? onOpenLink;

  final String placeholder;
  final bool readOnly;

  /// How much of the page's top something drawn over it covers: the first line starts below it.
  final double topClear;

  /// The editor's view, once there is one (for a test, or a screen's own controls).
  final ValueChanged<EditorView>? onView;

  /// The host's words for each English phrase the page shows or says ([notePagePhrases]): the Format bar's and the
  /// editor's own (a formula that could not be drawn, a footnote's panel). English where null; a phrase it does not
  /// know should be answered as it is. [placeholder] is the host's own and is shown as given.
  final String Function(String english)? words;

  @override
  State<NotePage> createState() => NotePageState();
}

class NotePageState extends State<NotePage> {
  final EditorController _controller = EditorController();
  final ScrollController _scroll = ScrollController();
  EditorView? _view;

  /// The view, once the editor has made it.
  EditorView? get view => _view;

  /// The editor's phrases in the host's words ([NotePage.words]), changed in place when those change.
  final Compartment _phrases = Compartment();
  late Map<String, String> _said = _phrasesOf(widget.words);

  static Map<String, String> _phrasesOf(String Function(String english)? words) =>
      words == null ? const <String, String>{} : <String, String>{for (final english in notePagePhrases) english: words(english)};

  /// The same each build: another list would be another editor (NoteEditorHost).
  late final List<Extension> _extensions = <Extension>[
    _phrases.of(EditorState.phrases.of(_said)),
    editorInput(),
    markExtensions(marks),
    itemExtensions(),
    drawnTables(),
    shortLinks(onOpen: widget.onOpenLink),
  ];

  /// What the editor was opened with: changes after are put in as changes ([didUpdateWidget]), never as a new value.
  late final String _opened = widget.text;

  @override
  void didUpdateWidget(NotePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final view = _view;
    if (view == null) return;
    final said = _phrasesOf(widget.words);
    if (!_samePhrases(said, _said)) {
      _said = said;
      view.dispatch(TransactionSpec(effects: <StateEffect<Object?>>[_phrases.reconfigure(EditorState.phrases.of(said))]));
    }
    // Shown already where the host handed them in through [show].
    show(widget.text);
  }

  static bool _samePhrases(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  /// Puts `text` into the editor now, as the least change from what it holds, and returns: the caret and what is
  /// being typed stay where they are, and the change is not a step of the undo (another device's edit). For a host
  /// that hears of new words between frames, so a key pressed before the page builds again is typed into them.
  /// Nothing where the editor already holds them; nothing before the editor has its view (it opens with
  /// [NotePage.text], and is brought to it once it has one).
  void show(String text) {
    final view = _view;
    if (view == null) return;
    final doc = view.state.doc.toString();
    if (doc == text) return;
    view.dispatch(_sync(doc, text));
  }

  /// Words from elsewhere as a transaction: the least change, marked a sync and kept out of the history, which maps
  /// what was typed here over it.
  static TransactionSpec _sync(String from, String to) =>
      TransactionSpec(changes: leastChange(from, to), userEvent: 'sync', annotations: <Annotation<Object?>>[Transaction.addToHistory.of(false)]);

  /// The one change that turns [from] into [to]: what lies between the start and the end they have alike.
  static ChangeSpec leastChange(String from, String to) {
    var start = 0;
    while (start < from.length && start < to.length && from.codeUnitAt(start) == to.codeUnitAt(start)) {
      start++;
    }
    var endFrom = from.length, endTo = to.length;
    while (endFrom > start && endTo > start && from.codeUnitAt(endFrom - 1) == to.codeUnitAt(endTo - 1)) {
      endFrom--;
      endTo--;
    }
    return ChangeSpec(from: start, to: endFrom, insert: to.substring(start, endTo));
  }

  void _adopt(EditorView view) {
    if (!mounted) return;
    setState(() => _view = view);
    widget.onView?.call(view);
    // Words that changed between the editor being made and its view being told.
    if (view.state.doc.toString() != widget.text) view.dispatch(_sync(view.state.doc.toString(), widget.text));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final media = MediaQuery.of(context);
    final keyboardUp = media.viewInsets.bottom > 0;
    final wide = media.size.width >= 600;
    final view = _view;
    final formatting = view != null && !widget.readOnly;
    final spec = NoteEditorSpec(
      value: _opened,
      onChange: widget.onChange,
      onView: _adopt,
      readOnly: widget.readOnly,
      placeholder: widget.placeholder,
      headClear: widget.topClear,
      footClear: keyboardUp && formatting ? formatBarHeight : 0,
    );
    return Stack(children: <Widget>[
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Expanded(
          child: CustomScrollView(
            controller: _scroll,
            slivers: <Widget>[
              SliverToBoxAdapter(child: SizedBox(height: widget.topClear + t.space(3))),
              NoteEditorHost(
                spec: spec,
                formats: marks,
                extensions: _extensions,
                draw: (context, view, env) => Editor(view: view, controller: _controller, env: env, footClear: spec.footClear, headerInset: widget.topClear, fill: true),
              ),
            ],
          ),
        ),
        // On a phone, the Format bar just above the keyboard while it is up. (The bar keys itself for each look.)
        if (formatting && keyboardUp && !wide) FormatBar(view: view, look: FormatBarLook.strip, words: widget.words),
      ]),
      // On a wide window with no keyboard up, a pill at the page's foot.
      if (formatting && !keyboardUp && wide)
        PositionedDirectional(
          end: t.space(4),
          bottom: media.padding.bottom + t.space(4),
          child: FormatBar(view: view, look: FormatBarLook.pill, words: widget.words),
        ),
    ]);
  }
}

/// The editor's own English phrases a note's page can show or say, each put through [NotePage.words] (by the
/// editor's phrases, `EditorState.phrase`): `$` stands for what is filled in (a footnote's name, why a formula
/// failed) and is to be kept in the translation.
const List<String> noteEditorPhrases = <String>[
  'Selection deleted',
  'Note',
  'Formula',
  r'This formula could not be drawn: $',
  r'Footnote $',
  r'Nothing written under [^$] yet.',
  'front matter',
];

/// Every English phrase that goes through [NotePage.words]: the Format bar's ([formatBarPhrases]) and the editor's
/// ([noteEditorPhrases]).
List<String> get notePagePhrases => <String>[...formatBarPhrases, ...noteEditorPhrases];
