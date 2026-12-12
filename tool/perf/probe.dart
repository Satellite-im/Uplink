// A profiler a test carries with it (docs/performance-audit-2.md): the test connects to its own VM's service, clears
// the CPU samples, does what is being measured, and writes where the samples fell. Used by test/perf_live (the live
// suite's files run under it) and integration_test/perf_app_test.dart (the Mac app in a profile build).
//
// vm_service comes with flutter_test, which is all a test needs.
// ignore_for_file: depend_on_referenced_packages
import 'dart:developer' as dev;
import 'dart:io';

import 'package:vm_service/vm_service.dart';
import 'package:vm_service/vm_service_io.dart';

class PerfProbe {
  PerfProbe._(this._service, this._from);
  final VmService _service;
  int _from;

  /// The probe, connected to this VM and with its samples cleared; null where the VM has no service (a release build).
  static Future<PerfProbe?> start() async {
    try {
      var info = await dev.Service.getInfo();
      if (info.serverWebSocketUri == null) info = await dev.Service.controlWebServer(enable: true, silenceOutput: true);
      final uri = info.serverWebSocketUri;
      if (uri == null) return null;
      final service = await vmServiceConnectUri(uri.toString());
      try {
        await service.setFlag('profiler', 'true');
      } catch (_) {}
      final probe = PerfProbe._(service, 0);
      await probe.mark();
      return probe;
    } catch (e) {
      stderr.writeln('PERF-PROBE none: $e');
      return null;
    }
  }

  /// From now: the samples so far are dropped.
  Future<void> mark() async {
    for (final i in (await _service.getVM()).isolates ?? const <IsolateRef>[]) {
      try {
        await _service.clearCpuSamples(i.id!);
      } catch (_) {}
    }
    _from = (await _service.getVMTimelineMicros()).timestamp!;
  }

  static String _name(ProfileFunction f) {
    final fn = f.function;
    if (fn is FuncRef) {
      final owner = fn.owner;
      final where = owner is ClassRef ? '${owner.name}.' : '';
      final url = f.resolvedUrl ?? '';
      final lib = url.indexOf('/lib/');
      final short = url.startsWith('package:') ? url.substring(8) : lib >= 0 ? url.substring(url.lastIndexOf('/', lib - 1) + 1) : url.split('/').last;
      return '$where${fn.name}  ($short)';
    }
    if (fn is NativeFunction) return '[native] ${fn.name}';
    return '$fn';
  }

  static bool _ours(ProfileFunction f) {
    final url = f.resolvedUrl ?? '';
    if (url.contains('/.pub-cache/') || url.contains('/flutter/packages/')) return false;
    return url.startsWith('package:ghost_messaging/') ||
        url.startsWith('package:glacier/') ||
        url.startsWith('package:uplink_') ||
        url.startsWith('package:ghost_relay/') ||
        url.contains('/perf-audit/lib/') ||
        url.contains('/packages/glacier/lib/') ||
        url.contains('/packages/uplink_');
  }

  /// Where the samples since [mark] fell, in every isolate, as words; [wall] is how long the clock says it was.
  Future<String> report(String title, {int lines = 30, Duration? wall}) async {
    final out = StringBuffer('##### $title\n');
    final to = (await _service.getVMTimelineMicros()).timestamp!;
    final seconds = (wall?.inMicroseconds ?? (to - _from)) / 1e6;
    for (final i in (await _service.getVM()).isolates ?? const <IsolateRef>[]) {
      CpuSamples got;
      try {
        got = await _service.getCpuSamples(i.id!, _from, to - _from);
      } catch (e) {
        continue;
      }
      final fns = got.functions ?? const <ProfileFunction>[];
      final samples = got.samples ?? const <CpuSample>[];
      final period = got.samplePeriod ?? 1000;
      final ms = samples.length * period / 1000;
      if (samples.length < 20) continue;
      out.writeln('\n=== isolate ${i.name}: ${samples.length} samples of $period us = ${ms.toStringAsFixed(0)} ms in ${seconds.toStringAsFixed(1)} s = ${(ms / 10 / seconds).toStringAsFixed(1)}% of one core');
      final self = <int, int>{}, total = <int, int>{}, began = <int, int>{}, ownSelf = <int, int>{};
      final tags = <String, int>{};
      for (final s in samples) {
        final stack = s.stack ?? const <int>[];
        if (stack.isEmpty) continue;
        self[stack.first] = (self[stack.first] ?? 0) + 1;
        for (final f in stack.toSet()) {
          total[f] = (total[f] ?? 0) + 1;
        }
        final outer = stack.lastWhere((f) => _ours(fns[f]), orElse: () => -1);
        began[outer] = (began[outer] ?? 0) + 1;
        // The nearest of the app's functions to the leaf: whose call the time was spent under.
        final inner = stack.firstWhere((f) => _ours(fns[f]), orElse: () => -1);
        ownSelf[inner] = (ownSelf[inner] ?? 0) + 1;
        final tag = '${s.vmTag ?? ''}${s.userTag == null || s.userTag == 'Default' ? '' : ' / ${s.userTag}'}';
        tags[tag] = (tags[tag] ?? 0) + 1;
      }
      void table(String name, Map<int, int> m, {bool Function(int)? keep}) {
        out.writeln('\n--- $name');
        final sorted = m.entries.where((e) => keep == null || keep(e.key)).toList()..sort((a, b) => b.value.compareTo(a.value));
        for (final e in sorted.take(lines)) {
          final n = e.key < 0 ? '(none of the app\'s on the stack)' : _name(fns[e.key]);
          out.writeln('${(e.value * period / 1000).toStringAsFixed(0).padLeft(7)} ms ${(100 * e.value / samples.length).toStringAsFixed(1).padLeft(5)}%  $n');
        }
      }

      out.writeln('\n--- by what the VM was doing');
      for (final e in (tags.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(8)) {
        out.writeln('${(e.value * period / 1000).toStringAsFixed(0).padLeft(7)} ms ${(100 * e.value / samples.length).toStringAsFixed(1).padLeft(5)}%  ${e.key}');
      }
      table('began by (the app\'s outermost function on the stack)', began);
      table('spent under (the app\'s function nearest the leaf)', ownSelf);
      table('the app\'s functions, with what they call', total, keep: (f) => _ours(fns[f]));
      table('self time, every function', self);
      final heavy = (self.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5).map((e) => e.key).toSet();
      final stacks = <String, int>{};
      for (final s in samples) {
        final stack = s.stack ?? const <int>[];
        if (stack.isEmpty || !heavy.contains(stack.first)) continue;
        final key = stack.take(14).map((f) => _name(fns[f]).split('  (').first).join(' < ');
        stacks[key] = (stacks[key] ?? 0) + 1;
      }
      out.writeln('\n--- commonest stacks under the heaviest functions (leaf first)');
      for (final e in (stacks.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(8)) {
        out.writeln('${(e.value * period / 1000).toStringAsFixed(0).padLeft(7)} ms  ${e.key}');
      }
    }
    return out.toString();
  }

  /// How much the Dart heap holds now, in megabytes, after asking for a collection; -1 where it could not be read.
  Future<double> heapMb() async {
    var used = 0;
    try {
      for (final i in (await _service.getVM()).isolates ?? const <IsolateRef>[]) {
        final m = await _service.getAllocationProfile(i.id!, gc: true);
        used += m.memoryUsage?.heapUsage ?? 0;
      }
      return used / 1048576;
    } catch (_) {
      return -1;
    }
  }

  /// Every class's live instances and bytes now, after a collection, in the main isolate: `Name (library)` to
  /// (instances, bytes). Two of these, one before and one after doing the same thing several times, say what grows.
  Future<Map<String, (int, int)>> instances() async {
    final out = <String, (int, int)>{};
    try {
      for (final i in (await _service.getVM()).isolates ?? const <IsolateRef>[]) {
        if (i.name != 'main') continue;
        // Twice: what the first collection's finalizers let go is gone by the second.
        await _service.getAllocationProfile(i.id!, gc: true);
        final m = await _service.getAllocationProfile(i.id!, gc: true);
        for (final c in m.members ?? const <ClassHeapStats>[]) {
          if ((c.instancesCurrent ?? 0) == 0) continue;
          final lib = (c.classRef?.library?.uri ?? '').replaceFirst(RegExp(r'^file://.*/lib/'), 'lib/');
          out['${c.classRef?.name} ($lib)'] = (c.instancesCurrent ?? 0, c.bytesCurrent ?? 0);
        }
      }
    } catch (_) {}
    return out;
  }

  /// What keeps instances of the class called [name] alive: for a few of them, the chain of objects from one the
  /// collector starts at down to it, each by its class and the field or slot that holds the next. Where a class's
  /// count grows between two [instances], this says who is holding on.
  Future<String> retainers(String name, {int of = 3, int depth = 40}) async {
    final out = StringBuffer();
    try {
      for (final i in (await _service.getVM()).isolates ?? const <IsolateRef>[]) {
        if (i.name != 'main') continue;
        final m = await _service.getAllocationProfile(i.id!, gc: true);
        for (final c in m.members ?? const <ClassHeapStats>[]) {
          if (c.classRef?.name != name || (c.instancesCurrent ?? 0) == 0) continue;
          out.writeln('${c.classRef?.name} (${c.classRef?.library?.uri}): ${c.instancesCurrent} alive');
          final set = await _service.getInstances(i.id!, c.classRef!.id!, 400);
          final all = set.instances ?? const <ObjRef>[];
          // Spread over the set: the first, one from the middle, the last made.
          final picks = <ObjRef>{for (var k = 0; k < of && all.isNotEmpty; k++) all[(k * (all.length - 1)) ~/ (of > 1 ? of - 1 : 1)]};
          final seen = <String, int>{};
          for (final o in picks) {
            final path = await _service.getRetainingPath(i.id!, o.id!, depth);
            final line = StringBuffer('  held by (${path.gcRootType}): ');
            for (final e in (path.elements ?? const <RetainingObject>[]).reversed) {
              final v = e.value;
              var what = v is InstanceRef ? (v.classRef?.name ?? v.kind ?? '?') : (v is ContextRef ? 'Context' : v is FieldRef ? 'static ${v.owner is ClassRef ? '${(v.owner as ClassRef).name}.' : ''}${v.name}' : v.runtimeType.toString());
              if (v is InstanceRef && v.kind == InstanceKind.kClosure) what = 'Closure(${v.closureFunction?.owner is FuncRef ? '${(v.closureFunction!.owner as FuncRef).name}.' : v.closureFunction?.owner is ClassRef ? '${(v.closureFunction!.owner as ClassRef).name}.' : ''}${v.closureFunction?.name})';
              final by = e.parentField ?? (e.parentListIndex != null ? '[${e.parentListIndex}]' : e.parentMapKey != null ? '{key}' : '');
              line.write('$what${by == '' ? '' : '.$by'} > ');
            }
            final text = line.toString();
            seen[text] = (seen[text] ?? 0) + 1;
          }
          for (final e in seen.entries) {
            out.writeln('${e.value} x ${e.key}');
          }
        }
      }
    } catch (e) {
      out.writeln('retainers failed: $e');
    }
    return out.toString();
  }

  /// The classes holding the most of the heap now (after a collection): bytes, instances, name.
  Future<String> heapTop({int lines = 25}) async {
    final out = StringBuffer();
    try {
      for (final i in (await _service.getVM()).isolates ?? const <IsolateRef>[]) {
        final m = await _service.getAllocationProfile(i.id!, gc: true);
        final members = [...?m.members]..sort((a, b) => (b.bytesCurrent ?? 0).compareTo(a.bytesCurrent ?? 0));
        out.writeln('=== heap of ${i.name}: ${((m.memoryUsage?.heapUsage ?? 0) / 1048576).toStringAsFixed(1)} MB used, ${((m.memoryUsage?.externalUsage ?? 0) / 1048576).toStringAsFixed(1)} MB outside it');
        for (final c in members.take(lines)) {
          out.writeln('${((c.bytesCurrent ?? 0) / 1048576).toStringAsFixed(2).padLeft(8)} MB ${(c.instancesCurrent ?? 0).toString().padLeft(9)}  ${c.classRef?.name} (${c.classRef?.library?.uri ?? ''})');
        }
      }
    } catch (e) {
      out.writeln('no heap: $e');
    }
    return out.toString();
  }

  Future<void> stop() => _service.dispose();
}
