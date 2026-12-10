// Every test file in test/ runs through here. With FIGMA_DUMP set, the pictures the tests take (run with
// --update-goldens) are written as dumps for Figma instead (test/support/figma_dump.dart, tool/figma/), and
// test/shots is left as it is. Without it, nothing changes.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/net/net.dart' show Net;
import 'package:ghost_messaging/wallet/chains.dart' show OwnChain;

import 'support/figma_dump.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (figmaDumpDir != null) goldenFileComparator = FigmaDumpComparator();
  // Direct's default is the device's kind (on a computer, off on a phone): under a test it is a phone's, whatever machine
  // runs the tests, unless a test says it is a computer (test/p2p_net_test.dart).
  Net.debugDirectByDefault = false;
  // Usernames on Monad (lib/me/name_chain.dart) are off under a test, so no lookup reads the real chain: a test of
  // them names its own contract (test/name_chain_test.dart).
  OwnChain.names = null;
  await testMain();
}
