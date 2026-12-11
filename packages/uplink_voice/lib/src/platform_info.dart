/// What kind of device this is, wherever the package runs: `dart:io`'s `Platform`'s own answers on a phone or a
/// computer (platform_info_io.dart), and none of the five in a browser (platform_info_web.dart), where `Platform`
/// throws whatever it is asked. The app's own lib/platform_info.dart, which a package can't reach, in small.
library;

export 'platform_info_io.dart' if (dart.library.js_interop) 'platform_info_web.dart';
