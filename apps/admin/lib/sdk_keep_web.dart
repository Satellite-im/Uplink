import 'package:ghost_messaging/web/browser.dart' show BrowserStore;

import 'sdk_spaces.dart';

/// The SDK spaces in the browser's store, sealed under its key as the account's own are (lib/web/browser_web.dart):
/// a page of the same address that reads the store sees only sealed bytes.
class BrowserSdkKeep implements SdkKeep {
  BrowserSdkKeep(this.store);
  final BrowserStore store;
  static const _name = 'admin-sdk-spaces';

  @override
  Future<String?> read() => store.readSealed(_name);

  @override
  Future<void> write(String json) => store.writeSealed(_name, json);
}
