/// The items drawn in the words: Ghost.md's `lib/editor/items/items.dart`, cut to what a note in Uplink has. Footnotes,
/// a to-do's box that a tap turns, and `[[Title]]` drawn as a link where whoever makes the editor says how one is
/// opened. Ghost.md's tags, task fields, counters, sums, a heading's progress, choices, board anchors, swipes, line
/// suggestions, linked to-dos and the bookmark belong to its library and its plugins, and are not here.
library;

import '../state/state.dart';
import 'footnotes.dart';
import 'open_heading.dart';
import 'task_toggle.dart';
import 'wiki_links.dart';

export 'box_taps.dart';
export 'footnotes.dart';
export 'open_heading.dart';
export 'task_toggle.dart';
export 'wiki_links.dart';

/// The items drawn in the words. `peek` is a preview, which takes no taps; `wiki` says how `[[Title]]` is looked up
/// and opened, and none draws no links; `openHeading` says `A name` in an open first heading.
Extension itemExtensions({WikiOptions? wiki, bool peek = false, bool openHeading = false}) => Extension.list(<Extension>[
  footnotes(),
  if (wiki != null) wikiLinks(wiki),
  if (!peek) taskToggle(),
  if (openHeading) openHeadingExtension(),
]);

/// `A name` in an open first heading (`open_heading.dart` `openHeading`), under a name that does not collide with
/// [itemExtensions]' switch.
Extension openHeadingExtension() => openHeading();
