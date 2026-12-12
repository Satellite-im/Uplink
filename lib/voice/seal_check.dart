/// Checking the signatures on a space's messages in bulk (lib/voice/space_seals.dart): P-256 in Dart on a computer or
/// a phone, a batch of them on an isolate of its own; the browser's own WebCrypto in a browser, where Dart's arithmetic
/// is too slow for a newcomer's history.
library;

export 'seal_check_io.dart' if (dart.library.js_interop) 'seal_check_web.dart';
