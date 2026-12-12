import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';

/// What may be published as a helper, and which pins a release goes out with (tool/lib/helper_pins.mjs; the second
/// audit of the bridges, 2026-12-12): never one built from other source than is checked out.
void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('helper_publish'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Object?> node(String script) async {
    final lib = Uri.file('${Directory.current.path}/tool/lib/helper_pins.mjs');
    final r = await Process.run('node', ['--input-type=module', '-e', 'import { notBuiltFrom, staleFor } from "$lib"; console.log(JSON.stringify($script));']);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return jsonDecode('${r.stdout}');
  }

  test('a file built elsewhere is taken only where its build says it was made from this very source', () async {
    const file = 'signal-sidecar.exe';
    File('${dir.path}/$file').writeAsBytesSync([1, 2, 3]);
    final sum = sha256.convert([1, 2, 3]).toString();
    final paper = File('${dir.path}/built-from.json');
    Future<Object?> why(String version) => node('notBuiltFrom(${jsonEncode(dir.path)}, "$file", "$version")');
    expect(await why('aaaaaaaaaaaa'), contains('no built-from.json'));
    // With PowerShell's mark in front, and its capitals.
    paper.writeAsStringSync('﻿${jsonEncode({file: {'version': 'aaaaaaaaaaaa', 'sha256': sum.toUpperCase()}})}');
    expect(await why('aaaaaaaaaaaa'), isNull);
    expect(await why('bbbbbbbbbbbb'), contains('was built from aaaaaaaaaaaa'));
    // Another build's paper beside this file.
    File('${dir.path}/$file').writeAsBytesSync([9]);
    expect(await why('aaaaaaaaaaaa'), contains('is not the file'));
    paper.writeAsStringSync('{}');
    expect(await why('aaaaaaaaaaaa'), contains('says nothing'));
    paper.writeAsStringSync('not json');
    expect(await why('aaaaaaaaaaaa'), contains('cannot be read'));
  });

  test('a Linux release knows the helpers pinned for other source, and takes one it cannot tell for one', () async {
    const pins = '{"linux-x64/slack": {version: "a"}, "linux-x64/gm": {version: "b"}, "mac-arm64/signal": {version: "c"}}';
    expect(await node('staleFor($pins, "linux-x64", ".", (n) => ({ slack: "a", gm: "b" })[n])'), isEmpty);
    expect(await node('staleFor($pins, "linux-x64", ".", (n) => ({ slack: "a", gm: "z" })[n])'), ['gm']);
    expect(await node('staleFor($pins, "linux-x64", ".", () => null)'), ['slack', 'gm']);
  });

  test('the release scripts ask both, and the Windows build writes its paper', () {
    expect(File('tool/release-linux.mjs').readAsStringSync(), contains("staleFor(readPins(ROOT), 'linux-x64', ROOT)"));
    expect(File('tool/release-helpers.mjs').readAsStringSync(), contains('notBuiltFrom(folder, fileName, version)'));
    final windows = File('.github/workflows/windows.yml').readAsStringSync();
    expect(windows, contains(r'Set-Content build\windows-helpers\built-from.json'));
    expect(windows, contains('build/windows-helpers/built-from.json'));
  });
}
