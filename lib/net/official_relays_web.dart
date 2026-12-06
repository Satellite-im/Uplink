/// In a browser the page may speak only to the names its policy allows (tool/deploy-site.mjs), so the official relays
/// are not asked from it (official_relays.dart).
library;

import 'official_relays.dart';

Future<({int ms, Map<String, Object?>? mesh})?> askRelay(OfficialRelay relay) async => null;
