// Every test file in test/ runs through here. With FIGMA_DUMP set, the pictures the tests take (run with
// --update-goldens) are written as dumps for Figma instead (test/support/figma_dump.dart, tool/figma/), and
// test/shots is left as it is. Without it, nothing changes.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'support/figma_dump.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (figmaDumpDir != null) goldenFileComparator = FigmaDumpComparator();
  await testMain();
}
