import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/perf/probe.dart';

/// One of the live suite's files (test/live) run whole under the profiler (tool/perf/probe.dart): its tests as they
/// are, and where the processor's time went written to PERF_OUT (default build/perf/live) when the last has run.
/// Several installs share the one isolate, so the time is every client's together: what is costly, not how costly for one.
void underProbe(String name, void Function() tests) {
  PerfProbe? probe;
  final clock = Stopwatch();
  setUpAll(() async {
    // The live suite's tests are skipped unless UPLINK_LIVE=1 (test/live/live_kit.dart): no profiler then either, so
    // these files cost a run of the whole suite nothing.
    if (Platform.environment['UPLINK_LIVE'] != '1') return;
    probe = await PerfProbe.start();
    clock.start();
  });
  // Declared first, so run last: after the file's own tearDowns.
  tearDownAll(() async {
    final p = probe;
    if (p == null) return;
    final dir = Directory(Platform.environment['PERF_OUT'] ?? 'build/perf/live')..createSync(recursive: true);
    final report = await p.report('$name (the live suite, ${clock.elapsed.inSeconds} s)', wall: clock.elapsed, lines: 40);
    File('${dir.path}/$name.txt').writeAsStringSync('$report\n${await p.heapTop(lines: 15)}');
    await p.stop();
  });
  tests();
}
