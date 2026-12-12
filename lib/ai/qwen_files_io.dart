/// The model's file on a phone or a computer (lib/ai/qwen.dart): fetched in pieces it can go on from, checked whole
/// against its SHA-256, and put in place only then.
library;

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../platform_info.dart';

/// Whether files can be kept here: yes, on a phone or a computer.
const bool filesHere = true;

/// The app's own folder where no start set one: an Android phone's files folder (the parent of its cache, as
/// lib/files/files_store.dart finds it). A computer's start sets its store's folder (lib/desktop/main.dart).
String? defaultFolder() => PlatformInfo.isAndroid ? '${Directory.systemTemp.parent.path}/files' : null;

/// The size of the file at [path], or null where there is none.
Future<int?> sizeOf(String path) async {
  final f = File(path);
  return await f.exists() ? f.length() : null;
}

/// Fetches [url] into [path], going on from the [path]`.part` an earlier try left; [got] is told the bytes in hand as
/// they come, and [stop] ends it early (the part is kept, to go on from). Throws where the server or the disk fails.
/// [most] is the size the file must be: a part already that long is left to be checked, with nothing asked of the
/// server, and no more than it is written (a chunk over, which tells the check that it is not the file).
/// The fetch goes the way every request of the app goes: through the relay where the person masks their address
/// (lib/net/tunnel/tunnel.dart's overrides).
Future<void> fetchInto(String url, String path, {int? most, required void Function(int got, int? whole) got, required bool Function() stop}) async {
  final part = File('$path.part');
  await part.parent.create(recursive: true);
  var have = await part.exists() ? await part.length() : 0;
  // The app was quit after the last of it came and before it was checked: asked for the bytes after its end, a server
  // refuses (416), every time.
  if (most != null && have == most) return;
  if (most != null && have > most) {
    await part.delete();
    have = 0;
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    Future<HttpClientResponse> ask() async {
      final request = await client.getUrl(Uri.parse(url));
      if (have > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      return request.close();
    }

    var response = await ask();
    if (response.statusCode == HttpStatus.requestedRangeNotSatisfiable && have > 0) {
      // Nothing after what is here, and it is not the whole file: begun again.
      await response.drain<void>();
      await part.delete();
      have = 0;
      response = await ask();
    }
    final goesOn = response.statusCode == HttpStatus.partialContent;
    if (response.statusCode != HttpStatus.ok && !goesOn) {
      await response.drain<void>();
      throw HttpException('The model\'s server answered ${response.statusCode}', uri: Uri.parse(url));
    }
    var done = goesOn ? have : 0;
    final whole = response.contentLength < 0 ? null : response.contentLength + done;
    final sink = part.openWrite(mode: goesOn ? FileMode.append : FileMode.write);
    try {
      await for (final chunk in response) {
        sink.add(chunk);
        done += chunk.length;
        got(done, whole);
        if (stop() || (most != null && done > most)) break;
      }
    } finally {
      await sink.close();
    }
  } finally {
    client.close(force: true);
  }
}

/// The SHA-256 of [path]`.part`, in lower-case hex.
Future<String> partSha256(String path) async => (await sha256.bind(File('$path.part').openRead()).first).toString();

/// Puts [path]`.part` in place as [path].
Future<void> keepPart(String path) async => File('$path.part').rename(path);

/// Deletes [path] and its part, where they are.
Future<void> deleteModel(String path) async {
  for (final f in [File(path), File('$path.part')]) {
    if (await f.exists()) await f.delete();
  }
}
