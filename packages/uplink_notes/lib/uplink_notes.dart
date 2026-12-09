/// Uplink's notes: Ghost.md's markdown editor (github.com/InfamousVague/glyph, `lib/editor`, `lib/note/note_editor.dart`
/// and `lib/note/format_bar.dart`), cut to its core for a note kept in Uplink. A note is typed as Markdown and drawn
/// as it is written: headings, emphasis, lists, to-dos a tap ticks, quotes, tables, links, code coloured by its
/// language, maths and Ghost.md's marks. What came from Ghost.md is under `lib/src` at the path it has there, so a
/// change on either side can be carried across file by file (UPSTREAM.md).
library;

export 'src/editor/editor.dart';
export 'src/editor/editor_widget.dart' show Editor, EditorController;
export 'src/editor/markdown_view.dart' show MarkdownView;
export 'src/editor/input/input.dart' show editorInput;
export 'src/editor/items/items.dart' show itemExtensions;
export 'src/editor/marks/marks.dart' show markExtensions, marks, GlyphFormat;
export 'src/editor/media/links.dart' show shortLinks;
export 'src/editor/placeholder.dart' show placeholder;
export 'src/editor/tables/tables.dart' show drawnTables;
export 'src/editor/view/base.dart' show noteExtensions;
export 'src/editor/view/editor_view.dart' show EditorView;
export 'src/editor/view/view_mode.dart' show NoteView, noteView;
export 'src/note/format_bar.dart';
export 'src/note/note_editor.dart';
export 'src/page/note_page.dart';
export 'src/sync/line_merge.dart' show mergeLines, lineChanges, applyLineChanges;
export 'src/sync/note_history.dart';
