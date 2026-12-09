/// Where Stardust can be spent from (Matt, 2026-12-09: "Stardust off iPhone"): not on an iPhone, as Withdraw already
/// isn't, for the App Store's rules on in-app currency (docs/stardust_token.md). There the shop's buying, VPN data
/// bought with Stardust and sending Stardust to a friend are left out; earning it and the balance still show.
library;

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../platform_info.dart';

abstract final class StardustHere {
  /// Whether Stardust is spent and sent from this device: everywhere but an iPhone, unless a test says.
  static bool get spends => !(_iPhone ?? PlatformInfo.isIOS);
  static bool? _iPhone;

  /// A test drawn as an iPhone (true), as any other device (false), or as it runs (null).
  @visibleForTesting
  static void testAsIPhone(bool? on) => _iPhone = on;
}
