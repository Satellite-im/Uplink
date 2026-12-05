/// Each space's messages as this device holds them, a file a space (Matt, 2026-12-05: "cache messages for up to 30 days
/// on the relay so circles and spaces don't loose messages"): the relay keeps a month of a space, and a device holds it
/// too, where it kept its newest 300 in the app's choices, every picture's thumbnail with them, all written again on every
/// message. Files where there are files (the same folder the ledger's is in, out of any backup: lib/net/kept_files.dart);
/// a browser keeps them in its choices as before.
library;

export 'space_history_io.dart' if (dart.library.js_interop) 'space_history_web.dart';
