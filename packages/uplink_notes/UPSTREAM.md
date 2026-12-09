# Where this came from

`lib/src` is Ghost.md's markdown editor, from github.com/InfamousVague/glyph at f582d3fe1c783150fa374ad8883ced7469c519db
(2026-12-07), each file at the path it has under that repository's `lib/`: `lib/src/editor/view/line.dart` is Ghost.md's
`lib/editor/view/line.dart`. Only what a note in Uplink uses was brought, and the files that tied it to the rest of
Ghost.md were cut:

| File | What was cut |
| --- | --- |
| `editor/items/items.dart` | rewritten: footnotes, the to-do box, wiki links, an open heading; none of Ghost.md's tags, fields, counters, sums, choices, anchors, swipes, suggestions, linked to-dos or bookmark |
| `editor/commands/task_toggle.dart` | the boards' fences settled with a tick, and the tick's sound |
| `editor/view/line_facts.dart` | the facts for films, places, pictures, board items and fences |
| `editor/tables/tables.dart`, `table_box.dart` | the AI's blanks in a cell and the Fill pill |
| `editor/media/links.dart` | item marks and the plugins' reads |
| `editor/marks/mark_notes.dart` | a filled blank's bracket |
| `editor/code/stream/js_mode.dart` | `package:archive`'s gzip for dart:io's, so the editor builds for the web |
| `art/app_icon.dart`, `art/lucide.g.dart` | Uplink's icons (`uplink_icons`), which draw the same names |
| `art/wisp_kit.dart` | changed: the heat's program is `shaders/wisp_bend.frag` shipped by this package (pubspec.yaml), read as `packages/uplink_notes/…` in the app and by its bare name in the package's own tests |

Changed for Uplink, not cut (each marked "What differs (Uplink)" where it is):

| File | What changed |
| --- | --- |
| `editor/looks/look.dart` | `LookEnv._coding`: a root with no `data-note-font` is not a coding face (Ghost.md's root always stamps one, Maple by default, and its typefaces.css makes a bare root Maple). Uplink's root stamps none and draws notes in the sans, which keeps its tracking and the app's font features. A root that says `maple` or `fira` is a coding face as before. |
| `editor/looks/code_themes.dart` | `CodeTheme.of`: a root with no `data-code-light` / `data-code-dark` gets `pastel` (`CodeTheme.defaultCodeTheme`, Ghost.md's default choice), where the page's stylesheet left ink; Uplink's root names none. A root that names one gets it as before. |
| `note/note_editor.dart` | `NoteEditorHost` shows `NoteEditorSpec.placeholder` (Ghost.md's "Write something." where it is empty), in a compartment so a new one is put in place; Ghost.md hard-coded its own words. |
| `note/format_bar.dart` | `FormatBar.words`: the host's words for each English phrase the bar shows or says (`formatBarPhrases`), applied as it draws. |
| `editor/maths/maths.dart`, `editor/items/footnotes.dart`, `editor/marks/mark_notes.dart`, `editor/view/extended.dart` | their panels' and the front matter fold's English words go through `EditorState.phrase`, so a host's phrases (`NotePage.words`) translate them. |

`editor/markdown_view.dart` and `editor/view/column.dart` (a note drawn to be read, as a card's peek) are as they are in glyph; they were stand-ins under `test/support` until Uplink drew Notes' row in Messages with `MarkdownView`.

Uplink's own, not from glyph: `lib/src/sync/` (the note merged across devices), `lib/src/page/` (the note's page, `NotePage`) and `lib/uplink_notes.dart` (what the package exports). Nothing in glyph is to be diffed against them.

`core/open_link.dart` keeps Ghost.md's `openLink`, which hands an address to the `ghost_md/open` MethodChannel. Uplink has no native side for that channel; the package uses only `canOpenLink` from the file, and a tapped link goes to the host's `NotePage.onOpenLink` (`shortLinks(onOpen:)`), which Uplink's Notes screen always gives. Do not call `openLink` from Uplink: it would fail quietly.

`third_party/flutter_math_fork` is Ghost.md's own copy of flutter_math_fork 0.7.4 (Apache 2.0), as its `UPSTREAM.md` says.

`test/editor` is Ghost.md's `test/editor` for what was brought, with `test/support` standing in for the parts of its
app the tests draw under (the root and the preferences) and `test/assets` holding its
stylesheets and faces. The cases of what was cut are left out, each file saying which.

To bring a later change across, diff the glyph file against the one here at the same path.
