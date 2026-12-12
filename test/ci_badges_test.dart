import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The README's table of checks and what draws it (tool/ci/badges.mjs), whose tests are in Node beside it: among them
/// that a submodule added to .gitmodules, or taken out, is so in the table and in the CI that tests it.
void main() {
  test('the README\'s badges, and the CI behind them, hold every repository Uplink is built from', () async {
    if ((await Process.run('which', ['node'])).exitCode != 0) return markTestSkipped('no node on this machine');
    final ran = await Process.run('node', ['--test', 'tool/ci/badges.test.mjs']);
    expect(ran.exitCode, 0, reason: '${ran.stdout}${ran.stderr}');
  });
}
