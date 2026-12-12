import 'start_io.dart' if (dart.library.js_interop) 'start_web.dart';

/// Uplink Admin: an Uplink account's circles and spaces looked after with Uplink's own screens (circle settings, roles,
/// members and bans, the chat), and spaces made with the SDK by their link and owner key. A device of the account,
/// in a window of its own on a computer (start_io.dart) or in a page (start_web.dart, satellite.im/sdk/admin).
Future<void> main() => adminMain();
