// ignore_for_file: avoid_print
/// Files spaces on Uplink's real relays (relay/lib/files.dart, relay/lib/shares.dart; lib/files/), as the app's own
/// FilesStore, DealRooms and FolderSyncEngine use them: every Files space is kept by the box whichever relay a device is
/// on (lib/net/official_relays.dart sharedHubFor), and a space's chat room tells its members the list grew.
///
///     UPLINK_LIVE=1 flutter test test/live/files_live_test.dart
///
/// Folded in from tool/net/live_files_test.dart and tool/net/live_deal_test.dart (which take dart-defines); the end to
/// end cases of test/files_space_test.dart, test/folder_sync_test.dart and test/my_files_drive_test.dart, on the box.
///
/// What it leaves: nothing. The relay counts Files spaces made from one address in a day (FilesConfig.spacesPerAddress,
/// 20 by default, and the address is Matt's own), so one run makes two: one Files space for every Files and deal-room
/// case, and one account drive for folder sync. Each file is deleted, each link removed, and both spaces removed by
/// their owner (`DELETE /files/<space>`). Files are small (under 2 MB a run); the over-limit file is a sparse one that is
/// refused before a byte of it is read, and the space's room is filled by promised blobs that never get a byte and are
/// let go at once.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/files/deal_link.dart';
import 'package:ghost_messaging/files/drive.dart';
import 'package:ghost_messaging/files/files_api.dart';
import 'package:ghost_messaging/files/files_store.dart';
import 'package:ghost_messaging/files/folder_sync.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/file_seal.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/net/official_relays.dart';
import 'package:ghost_messaging/site.dart' show backendHost;
import 'package:ghost_messaging/voice/hangout.dart' show OutgoingFile;
import 'package:ghost_messaging/voice/voice.dart';

import 'live_kit.dart';

/// Random bytes, the same for the same [seed].
Uint8List bytesOf(int n, int seed) {
  final r = Random(seed);
  return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
}

/// Where the app puts a Files space's files for a device on [on]: the box's /files, from any of Uplink's relays.
Uri filesBaseFor(OfficialRelay on) => FilesApi.baseFor(sharedHubFor(on.hub));

/// [method] [path] (with its query) on [base]'s server, signed as the app signs a Files write (FilesApi._headers,
/// relay/lib/files.dart signedWords) by [by], with [token] as the space's where given: its status and its JSON.
Future<({int status, Map<String, dynamic> json})> signedFiles(Uri base, String method, String path, NetSigner by, {String? token, Object? json}) async {
  final body = json == null ? const <int>[] : utf8.encode(jsonEncode(json));
  final time = DateTime.now().millisecondsSinceEpoch;
  final words = 'ghost-files v1\n$method\n$path\n$time\n${crypto.sha256.convert(body)}';
  final sig = await by.sign(utf8.encode(words));
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.openUrl(method, base.replace(path: path, query: null));
    req.headers
      ..set('x-ghost-key', base64Encode(by.publicKey))
      ..set('x-ghost-time', '$time')
      ..set('x-ghost-sig', base64Encode(sig));
    if (token != null) req.headers.set('authorization', 'Ghost $token');
    if (json != null) req.headers.contentType = ContentType.json;
    req.contentLength = body.length;
    req.add(body);
    final res = await req.close().timeout(const Duration(seconds: 20));
    final text = await res.transform(utf8.decoder).join();
    Map<String, dynamic> m;
    try {
      m = (jsonDecode(text) as Map).cast<String, dynamic>();
    } catch (_) {
      m = {'text': text};
    }
    return (status: res.statusCode, json: m);
  } finally {
    client.close(force: true);
  }
}

/// A plain request to [url], as a browser with nothing of the space's sends it (the deal room's viewer, site/d/deal.js):
/// its status, its bytes, and its JSON where it is JSON.
Future<({int status, Uint8List bytes, Map<String, dynamic>? json})> plain(String method, Uri url, {Object? json, Map<String, String> headers = const {}}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.openUrl(method, url);
    headers.forEach(req.headers.set);
    if (json != null) {
      final body = utf8.encode(jsonEncode(json));
      req.headers.contentType = ContentType.json;
      req.contentLength = body.length;
      req.add(body);
    }
    final res = await req.close().timeout(const Duration(seconds: 20));
    final out = BytesBuilder(copy: false);
    await for (final piece in res) {
      out.add(piece);
    }
    final bytes = out.takeBytes();
    Map<String, dynamic>? m;
    try {
      m = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, dynamic>();
    } catch (_) {}
    return (status: res.statusCode, bytes: bytes, json: m);
  } finally {
    client.close(force: true);
  }
}

/// The deal room's viewer (site/d/deal.js) in Dart: what the link's `#` holds, and the relay's address it reads from.
({String id, Uint8List key, Uri base}) openDealUrl(String url) {
  final hash = url.substring(url.indexOf('#'));
  final m = RegExp(r'^#([0-9a-f]{32})\.([A-Za-z0-9_-]{43})(?:@([a-z0-9.-]+(?::\d{1,5})?))?$').firstMatch(hash);
  expect(m, isNotNull, reason: 'the viewer reads the link: $url');
  final host = m!.group(3);
  final u = Uri.parse(url);
  final origin = host == null ? '${u.scheme}://${u.authority}' : 'https://$host';
  return (id: m.group(1)!, key: base64Url.decode(base64Url.normalize(m.group(2)!)), base: Uri.parse('$origin/share/${m.group(1)}'));
}

/// One of a link's files as the viewer opens it: its sealed bytes a chunk at a time (FileSeal's chunks, as deal.js
/// opens them), checked whole.
Uint8List openDealFile(Map f, Uint8List sealed) {
  final chunk = (f['c'] as num?)?.toInt() ?? 262144, total = (f['z'] as num).toInt();
  final n = max(1, (total + chunk - 1) ~/ chunk);
  final key = base64Decode(f['k'] as String), prefix = base64Decode(f['p'] as String);
  final out = BytesBuilder(copy: false);
  var at = 0;
  for (var i = 0; i < n; i++) {
    final want = (i < n - 1 ? chunk : total - (n - 1) * chunk) + 16;
    final opened = FileSeal.openChunk(key, prefix, f['b'] as String, i, i == n - 1, Uint8List.sublistView(sealed, at, at + want));
    expect(opened, isNotNull, reason: 'chunk $i of ${f['n']} opens with the key in the link');
    out.add(opened!);
    at += want;
  }
  expect(at, sealed.length, reason: 'nothing after the last chunk');
  return out.takeBytes();
}

/// [blob]'s sealed bytes [start] to [end] (inclusive), read by Range.
Future<List<int>> _rest(FilesApi api, String blob, int start, int end) async {
  final out = BytesBuilder();
  await for (final piece in await api.read(blob, start: start, end: end)) {
    out.add(piece);
  }
  return out.takeBytes();
}

/// The hub's rooms in this test alone: for a circle made here, whose keys are what is tested, not its rooms.
class _LocalRoute implements VoiceRoute {
  _LocalRoute(this.me);
  @override
  final String me;
  @override
  Future<List<String>> join(String room, String token) async => const [];
  @override
  void leave(String room) {}
  @override
  void send(String room, Uint8List bytes) {}
  @override
  void look(String room, String token) {}
  @override
  void unlook(String room) {}
  @override
  Stream<RoomEvent> get events => const Stream.empty();
  @override
  Stream<({String room, String from, Uint8List bytes})> get packets => const Stream.empty();
  @override
  Stream<({String room, List<String> members})> get looks => const Stream.empty();
}

class _MemoryVault implements DealKeyVault {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}

void main() {
  setUpAll(openNetwork);

  // The app in a browser at satellite.im/app/ (lib/web/app.dart): its hub is the page's own address's (hubFor, no
  // GHOST_WEB_HUB in that build: wss://satellite.im/hub), and a page may speak only to what its policy's connect-src
  // names, and read only answers a relay lets its origin read. Its Files store asks FilesStore.baseOn(its route), as a
  // page (sharedHubAsPage: PlatformInfo.isWeb is the build's, false here).
  test('the app in a browser at satellite.im/app/ may reach the Files its store asks', () async {
    final page = Uri.parse('https://satellite.im/app/');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    addTearDown(client.close);
    final res = await (await client.getUrl(page)).close();
    await res.drain<void>();
    expect(res.statusCode, 200);
    final policy = res.headers.value('content-security-policy') ?? '';
    final connect = RegExp(r'connect-src ([^;]*)').firstMatch(policy)?.group(1)?.split(' ') ?? const <String>[];
    expect(connect, isNotEmpty, reason: 'the page says what it may connect to');
    // lib/web/app.dart hubFor(address) with no hub built in: the page's own host, /hub.
    final hub = 'wss://${page.host}/hub';
    sharedHubAsPage = true;
    addTearDown(() => sharedHubAsPage = null);
    final files = FilesStore.baseOn(HubVoiceRoute(HubCarrier(url: hub, signer: KeysSigner(NetKeys.generate()))))!;
    print('the page\'s hub $hub; its Files at $files; connect-src $connect');
    // Where that is the box by the page's name, it is the box's one store, which every app's Files are in.
    if (files.host != box.host) {
      final there = await plain('GET', files), boxs = await plain('GET', Uri.parse('https://${box.host}/files'));
      expect([there.status, there.json], [boxs.status, boxs.json], reason: '$files is another store than the box\'s');
    }
    final origin = '${files.scheme}://${files.authority}';
    final allowed = origin == '${page.scheme}://${page.authority}' && connect.contains("'self'") || connect.any((c) => c.endsWith('/') ? '$files/'.startsWith(c) : '$files' == c || '$files/'.startsWith('$c/'));
    // And where it is another origin, the relay there must let the page read its answers (a preflight for a signed PUT).
    String? cors;
    if (origin != '${page.scheme}://${page.authority}') {
      final pre = await client.openUrl('OPTIONS', Uri.parse('$files/${'0' * 32}/list'));
      pre.headers
        ..set('origin', '${page.scheme}://${page.authority}')
        ..set('access-control-request-method', 'PUT')
        ..set('access-control-request-headers', 'authorization, x-ghost-key, x-ghost-time, x-ghost-sig');
      final got = await pre.close();
      await got.drain<void>();
      cors = got.headers.value('access-control-allow-origin');
      print('preflight from ${page.authority} to $origin: ${got.statusCode}, allow-origin $cors');
    }
    final problems = [
      if (!allowed) 'the page\'s policy blocks its own Files store: $files is not in connect-src (sharedHubFor sends the browser to the box by another name)',
      if (origin != '${page.scheme}://${page.authority}' && cors != '${page.scheme}://${page.authority}' && cors != '*') '$origin does not let ${page.authority} read its answers (no access-control-allow-origin)',
    ];
    expect(problems, isEmpty);
  }, skip: unlessLive);

  group('one Files space on the box, its owner on Frankfurt\'s relay and a member on New Jersey\'s', () {
    late Directory dir;
    late LiveInstall maya, sam;
    late VoiceChannel space;
    late FilesStore a, b;
    late Uri base;
    final stores = <FilesStore>[];

    FilesStore device(LiveInstall who, String name, {VoiceRoute? route, Duration poll = const Duration(minutes: 30)}) {
      final s = FilesStore.forTest(base: filesBaseFor(who.relay), signer: who.signer, data: Directory('${dir.path}/$name-${stores.length}'), route: route, name: name, poll: poll);
      stores.add(s);
      return s;
    }

    File fileOf(String name, Uint8List bytes) => File('${dir.path}/in/${stores.length}/$name')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes);

    /// [s]'s upload of [name] listed on its own device: its file.
    Future<SpaceFile> uploaded(FilesStore s, VoiceChannel c, String name) async {
      await until(() => s.of(c).files.values.any((f) => f.name == name), () => '$name: ${s.transfers.where((t) => t.name == name).map((t) => '${t.state.name} ${t.error}').join(', ')}', within: const Duration(seconds: 60));
      return s.of(c).files.values.firstWhere((f) => f.name == name);
    }

    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('uplink-live-files');
      final up = await Future.wait([LiveInstall.up(relay('fra')), LiveInstall.up(relay('ewr'))]);
      maya = up[0];
      sam = up[1];
      space = VoiceChannel(seed: NetCrypto.hex(NetCrypto.randomBytes(32)), name: 'Live check', kind: SpaceKind.files, owner: NetCrypto.hex(maya.keys.public));
      // Each in the space's chat room on their own relay, as the app is while a space shows: how a member is told the
      // list grew (FilesStore._ping), from one relay to the other.
      final mayaRoute = HubVoiceRoute(maya.hub), samRoute = HubVoiceRoute(sam.hub);
      await Future.wait([mayaRoute.join(space.chatRoom, space.chatToken), samRoute.join(space.chatRoom, space.chatToken)]);
      a = device(maya, 'Maya', route: mayaRoute);
      b = device(sam, 'Sam', route: samRoute);
      base = filesBaseFor(maya.relay);
    });

    tearDownAll(() async {
      // The space and all it holds, removed by its owner; then nothing more is asked of it.
      try {
        final api = a.dealAccess(space);
        if (api != null) {
          final gone = await signedFiles(api.base, 'DELETE', '${api.base.path}/${api.space}', maya.signer, token: api.token);
          print('space removed: ${gone.status} ${gone.json}');
        }
      } catch (e) {
        print('space not removed: $e');
      }
      for (final s in stores) {
        await s.clear();
      }
      await dir.delete(recursive: true);
    });

    test('every relay sends Files to the box: both members\' stores ask deepspaceshipping.co/files', () {
      expect(filesBaseFor(relay('fra')).toString(), 'https://$backendHost/files');
      expect(filesBaseFor(relay('ewr')).toString(), 'https://$backendHost/files');
      expect(filesBaseFor(box).toString(), 'https://$backendHost/files');
    }, skip: unlessLive);

    test('made by its owner, a file goes up sealed; the member on another relay is told through the room and brings it down whole', () async {
      await a.open(space);
      await b.open(space);
      expect(a.of(space).error, isNull, reason: '${a.of(space).error}');
      expect(b.of(space).error, isNull, reason: '${b.of(space).error}');
      expect(a.of(space).info!.owner, space.owner, reason: 'the relay took its owner from the owner\'s own opening');
      final data = bytesOf(700 * 1000, 17); // three chunks of 256 KiB
      final t0 = DateTime.now();
      a.upload(space, [fileOf('report.pdf', data).path]);
      final mine = await uploaded(a, space, 'report.pdf');
      print('up: ${DateTime.now().difference(t0).inMilliseconds} ms');
      // Sam's store reads the log only every half hour: the file reaches him by the room's word alone.
      final t1 = DateTime.now();
      await until(() => b.of(space).files.containsKey(mine.id), () => 'Sam never told (his list: ${b.of(space).files.length}, error ${b.of(space).error})', within: const Duration(seconds: 20));
      print('told across relays: ${DateTime.now().difference(t1).inMilliseconds} ms');
      final f = b.of(space).files[mine.id]!;
      expect([f.name, f.size, f.by, f.byName, f.kind], ['report.pdf', data.length, maya.id, 'Maya', FileKind.pdf]);
      expect(f.sha, crypto.sha256.convert(data).toString());
      final t2 = DateTime.now();
      final path = await b.fetch(space, f);
      print('down: ${DateTime.now().difference(t2).inMilliseconds} ms');
      expect(await File(path).readAsBytes(), data, reason: 'it came down whole');
      // The relay counts the sealed file and the log against the space's room.
      await b.of(space).refresh();
      expect(b.of(space).info!.used, inInclusiveRange(FileSeal.sealedSize(data.length), FileSeal.sealedSize(data.length) + 64 * 1024));
      expect(await a.delete(space, mine), isTrue);
      await until(() => !b.of(space).files.containsKey(mine.id), () => 'the delete never reached Sam', within: const Duration(seconds: 20));
      await b.of(space).refresh();
      expect(b.of(space).info!.used, lessThan(64 * 1024), reason: 'the owner\'s delete let the blob go on the relay');
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

    test('renamed, foldered and moved by the owner, seen by the member; the member can\'t touch the owner\'s file, the owner can remove the member\'s', () async {
      await a.open(space);
      await b.open(space);
      a.upload(space, [fileOf('a.txt', bytesOf(2000, 1)).path]);
      final hers = await uploaded(a, space, 'a.txt');
      b.upload(space, [fileOf('b.txt', bytesOf(3000, 2)).path], folder: 'Sam\'s');
      final his = await uploaded(b, space, 'b.txt');
      await until(() => a.of(space).files.containsKey(his.id), () => 'Sam\'s file never reached Maya');
      expect(a.of(space).files[his.id]!.folder, 'Sam\'s');
      // Sam may not change Maya's: refused before anything is sent.
      expect(b.canChange(space, hers), isFalse);
      expect(await b.rename(space, b.of(space).files[hers.id]!, 'mine.txt'), isFalse);
      // Nor can he let its blob go on the relay, asking it himself.
      final api = b.dealAccess(space)!;
      final refused = await signedFiles(api.base, 'DELETE', '${api.base.path}/${api.space}/blobs/${hers.id}', sam.signer, token: api.token);
      expect(refused.status, HttpStatus.forbidden, reason: '${refused.json}');
      // Maya renames hers, makes a folder and moves it there.
      expect(await a.rename(space, hers, 'plan.txt'), isTrue);
      expect(await a.newFolder(space, 'Plans'), isTrue);
      expect(await a.move(space, a.of(space).files[hers.id]!, 'Plans'), isTrue);
      await until(() => b.of(space).files[hers.id]?.name == 'plan.txt' && b.of(space).files[hers.id]?.folder == 'Plans', () => 'Sam sees ${b.of(space).files[hers.id]?.name} in ${b.of(space).files[hers.id]?.folder}');
      expect(b.of(space).folders, containsAll(['Plans', 'Sam\'s']));
      // The renamed file still comes down whole, by its new name.
      expect(await File(await b.fetch(space, b.of(space).files[hers.id]!)).readAsBytes(), bytesOf(2000, 1));
      // The owner removes Sam's file, and its blob goes on the relay.
      expect(await a.delete(space, a.of(space).files[his.id]!), isTrue);
      await until(() => !b.of(space).files.containsKey(his.id), () => 'Sam still lists his removed file');
      final st = await plain('GET', base.replace(path: '${api.base.path}/${api.space}/blobs/${his.id}/state'), headers: {'authorization': 'Ghost ${api.token}'});
      expect(st.status, HttpStatus.notFound, reason: 'its blob let go: ${st.json}');
      expect(await a.delete(space, a.of(space).files[hers.id]!), isTrue);
      expect(await a.removeFolder(space, 'Plans'), isTrue);
      expect(await a.removeFolder(space, 'Sam\'s'), isTrue);
      await until(() => b.of(space).files.isEmpty && b.of(space).folders.isEmpty, () => 'Sam still has ${b.of(space).files.length} files, ${b.of(space).folders}');
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

    test('an upload stopped by the app closing picks up where the relay says it got to; a download cut short goes on by Range', () async {
      final data = bytesOf(2 * 1000 * 1000, 11); // eight chunks, one a request
      final first = FilesStore.forTest(base: base, signer: maya.signer, data: Directory('${dir.path}/Maya-resume'), piece: 1);
      stores.add(first);
      first.upload(space, [fileOf('big.zip', data).path]);
      await until(() => first.transfers.isNotEmpty && first.transfers.first.blob != null && first.transfers.first.done > FileSeal.chunk, () => 'never started: ${first.transfers.firstOrNull?.error}');
      final blob = first.transfers.first.blob!;
      await first.clear(); // the app closed part way: the queue on disk is what is left
      final access = a.dealAccess(space)!;
      final api = FilesApi(base: access.base, space: access.space, token: access.token, signer: access.signer);
      addTearDown(api.close);
      final st = await api.state(blob);
      print('the relay had ${st.have} of ${st.size} sealed bytes when the app closed');
      expect(st.done, isFalse);
      // Seen by the owner's other store as an unfinished upload holding its room, until it is finished.
      await a.open(space);
      await a.of(space).refresh();
      expect(a.of(space).info!.parts.map((p) => p.id), contains(blob));
      final second = FilesStore.forTest(base: base, signer: maya.signer, data: Directory('${dir.path}/Maya-resume'), piece: 4);
      stores.add(second);
      await second.start();
      expect(second.transfers.single.blob, blob);
      final f = await uploaded(second, space, 'big.zip');
      expect(f.id, blob, reason: 'the same blob, not one started again');
      expect(File('${dir.path}/Maya-resume/queue.json').readAsStringSync(), '[]');

      // Sam has two chunks and part of a third: the part is cut back and the rest asked for by Range.
      await b.open(space);
      await until(() => b.of(space).files.containsKey(blob), () => 'Sam never told of big.zip');
      final mine = b.of(space).files[blob]!;
      final part = File(b.cachedPath(mine).replaceFirst(RegExp(r'/[^/]+/[^/]+$'), '/${mine.id}.part'))..parent.createSync(recursive: true);
      part.writeAsBytesSync(data.sublist(0, 2 * FileSeal.chunk + 100));
      expect(await File(await b.fetch(space, mine)).readAsBytes(), data);
      // A Range read of the sealed blob through the relay's front door answers just those bytes.
      final head = BytesBuilder();
      await for (final piece in await api.read(blob, start: FileSeal.chunk + FileSeal.tag, end: FileSeal.chunk + FileSeal.tag + 99)) {
        head.add(piece);
      }
      expect(head.length, 100);
      expect(FileSeal.openChunk(f.key, f.prefix, blob, 1, false, [...head.takeBytes(), ...await _rest(api, blob, FileSeal.chunk + FileSeal.tag + 100, 2 * (FileSeal.chunk + FileSeal.tag) - 1)]), data.sublist(FileSeal.chunk, 2 * FileSeal.chunk));
      expect(await a.delete(space, a.of(space).files[blob] ?? mine), isTrue);
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

    // A chat space's attachment (Matt, 2026-11-18: "full support for uploading attachements gifs stickers etc"): sealed
    // into the Files room its seed makes, in no list; the message carries it. Here under this space's own seed, so the
    // relay is asked for no other space.
    test('a chat message\'s file goes up under its space\'s seed, in no list, and comes down whole from the message alone', () async {
      final chat = VoiceChannel(seed: space.seed, name: 'Lounge', kind: SpaceKind.text, owner: space.owner);
      final sams = FilesStore.forTest(base: filesBaseFor(sam.relay), signer: sam.signer, data: Directory('${dir.path}/Sam-chat'), name: 'Sam');
      final mayas = FilesStore.forTest(base: filesBaseFor(maya.relay), signer: maya.signer, data: Directory('${dir.path}/Maya-chat'), name: 'Maya');
      stores.addAll([sams, mayas]);
      final data = bytesOf(600 * 1000, 3);
      final f = OutgoingFile(path: fileOf('beach.gif', data).path, name: 'beach.gif', size: data.length, mime: 'image/gif');
      var moved = 0;
      final up = await sams.uploadForChat(chat, f, byName: 'Sam', thumbMost: 4096, moved: () => moved++);
      expect([up.name, up.by, up.byName, up.size, f.progress], ['beach.gif', sam.id, 'Sam', data.length, 1]);
      expect(moved, greaterThan(0));
      expect(sams.of(chat).files, isEmpty, reason: 'no `add` in the space\'s log');
      // The message as it travels (SpaceFile.toJson), read back on Maya's device: brought down and opened.
      final said = SpaceFile.fromJson(jsonDecode(jsonEncode(up.toJson())), by: sam.id)!;
      expect(await File(await mayas.fetch(chat, said)).readAsBytes(), data);
      await mayas.open(chat);
      expect(mayas.of(chat).files.containsKey(up.id), isFalse);
      // Its blob holds the space's room until someone removes it: its sender does.
      final access = sams.dealAccess(chat)!;
      final gone = await signedFiles(access.base, 'DELETE', '${access.base.path}/${access.space}/blobs/${up.id}', sam.signer, token: access.token);
      expect(gone.status, 200, reason: '${gone.json}');
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

    test('the limits: GET /files says them, the space says the same, a file over them and a space past its room are refused', () async {
      final said = await relayGet(box, '/files');
      expect(said.status, 200);
      final limits = (said.body! as Map).cast<String, dynamic>();
      final maxFile = (limits['maxFile'] as num).toInt(), quota = (limits['quota'] as num).toInt();
      print('the box\'s Files limits: a file ${maxFile ~/ 1000000} MB, a space ${quota ~/ 1000000} MB');
      expect(maxFile, greaterThan(0));
      expect(quota, greaterThanOrEqualTo(maxFile));
      await a.open(space);
      final info = a.of(space).info!;
      expect([info.maxFile, info.quota], [maxFile, quota], reason: 'what a space says is what /files says');
      // Each relay says its own limits; the app asks only the box's.
      final ewr = await relayGet(relay('ewr'), '/files');
      print('New Jersey\'s own /files (never asked by the app): ${ewr.text}');

      // The app: a file over the limit fails with its words, can't be tried again, and nothing of it goes up. It is a
      // sparse file, refused before a byte of it is read (sealed it is bigger than the limit).
      final big = File('${dir.path}/in/huge.iso')..parent.createSync(recursive: true);
      final raf = big.openSync(mode: FileMode.write)..truncateSync(maxFile - 100);
      raf.closeSync();
      a.upload(space, [big.path]);
      final t = a.transfers.lastWhere((t) => t.name == 'huge.iso');
      await until(() => t.state == TransferState.failed || t.blob != null || (t.status ?? '').isNotEmpty, () => 'it was neither refused nor started: ${t.state.name}');
      if (t.state != TransferState.failed) {
        await a.cancel(t);
        fail('a file over the limit was started (${t.status}, blob ${t.blob})');
      }
      expect(t.error, startsWith('Too big: files can be up to '));
      expect(t.retryable, isFalse, reason: 'trying again can never mend it');
      expect(t.blob, isNull, reason: 'no room was asked for it');
      await a.cancel(t);
      big.deleteSync();

      // The relay: a blob over the limit is refused (413), and room past the space's is refused (507), as the app
      // reads them (FilesStore._runUpload).
      final access = a.dealAccess(space)!;
      final api = FilesApi(base: access.base, space: access.space, token: access.token, signer: access.signer);
      try {
        await expectLater(api.newBlob(maxFile + 1), throwsA(isA<FilesError>().having((e) => e.status, 'status', HttpStatus.requestEntityTooLarge)));
        // Filled with promises (room asked for, never a byte sent), then one more: refused as full.
        final promised = <String>[];
        try {
          var used = (await api.info()).used;
          while (quota - used >= maxFile) {
            promised.add(await api.newBlob(maxFile));
            used += maxFile;
          }
          final over = quota - used + 1;
          await expectLater(api.newBlob(over), throwsA(isA<FilesError>().having((e) => e.status, 'status', HttpStatus.insufficientStorage).having((e) => e.message, 'message', contains('This space'))));
          final parts = (await api.info()).parts;
          expect(parts.map((p) => p.id).toSet(), promised.toSet(), reason: 'promised room is listed as unfinished uploads');
        } finally {
          for (final id in promised) {
            await api.deleteBlob(id);
          }
        }
        expect((await api.info()).parts, isEmpty, reason: 'the promises let go');
      } finally {
        api.close();
      }
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 2)));

    test('a deal room\'s link: opened as the viewer opens it, views counted for its maker only, turned off, run out, removed', () async {
      await a.open(space);
      final memo = Uint8List.fromList(utf8.encode([for (var i = 1; i <= 2000; i++) '$i. Uplink keeps files sealed end to end.'].join('\n')));
      final picture = bytesOf(300 * 1000, 5);
      a.upload(space, [fileOf('Seed memo.txt', memo).path, fileOf('Logo.png', picture).path]);
      final m = await uploaded(a, space, 'Seed memo.txt');
      final p = await uploaded(a, space, 'Logo.png');
      final other = bytesOf(1000, 6);
      a.upload(space, [fileOf('not shared.bin', other).path]);
      final notShared = await uploaded(a, space, 'not shared.bin');
      final access = a.dealAccess(space)!;
      final rooms = DealRooms(vault: _MemoryVault());
      final link = await rooms.make(filesBase: access.base, space: access.space, token: access.token, signer: access.signer, life: DealLife.day, manifest: DealManifest(title: 'Project Lantern', from: 'Maya', files: [m, p], watermark: true, downloads: false));
      print('link: ${link.url.substring(0, link.url.indexOf('#'))}#…');
      // The box is satellite.im's: the link names no relay, and the viewer reads from satellite.im.
      expect(link.url, matches(RegExp(r'^https://satellite\.im/d/#[0-9a-f]{32}\.[A-Za-z0-9_-]{43}$')));
      final view = openDealUrl(link.url);
      expect(view.base.toString(), 'https://satellite.im/share/${link.id}');

      // The viewer itself is up, and is this checkout's (the words each seal is bound to must match).
      final page = await plain('GET', Uri.parse('https://satellite.im/d/'));
      expect(page.status, 200);
      final js = await plain('GET', Uri.parse('https://satellite.im/d/deal.js'));
      expect([js.status, utf8.decode(js.bytes) == File('site/d/deal.js').readAsStringSync()], [200, true], reason: 'the deployed viewer is not site/d/deal.js');
      // Opened by someone with nothing of the space: the description, each file, whole.
      final opened = await plain('GET', view.base);
      expect(opened.status, 200, reason: '${opened.json}');
      final manifest = jsonDecode(utf8.decode(dealOpen(view.key, opened.json!['manifest'] as String)!)) as Map;
      expect([manifest['t'], manifest['from'], manifest['wm'], manifest['dl']], ['Project Lantern', 'Maya', true, false]);
      final files = (manifest['f'] as List).cast<Map>();
      expect(files.map((f) => f['n']), ['Seed memo.txt', 'Logo.png']);
      for (final (i, want) in [memo, picture].indexed) {
        final got = await plain('GET', view.base.replace(path: '${view.base.path}/blob/${files[i]['b']}'));
        expect(got.status, 200);
        expect(openDealFile(files[i], got.bytes), want, reason: '${files[i]['n']} opened whole');
      }
      // Only what the link names: the space's other file is not reached through it.
      final notIn = await plain('GET', view.base.replace(path: '${view.base.path}/blob/${notShared.id}'));
      expect(notIn.status, HttpStatus.notFound);
      // The same link opened through another of Uplink's relays: each relay keeps its own links, and only the box has
      // the space, so a link is the box's (the app never names another: sharedHubFor).
      final elsewhere = await plain('GET', Uri.parse('https://${relay('ewr').host}/share/${link.id}'));
      print('the link asked of New Jersey\'s relay: ${elsewhere.status} ${elsewhere.json}');

      // Two views, as the viewer writes them: the link, then the memo, by someone who said who they are.
      const ua = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36';
      for (final f in [-1, 0]) {
        final v = dealSeal(view.key, utf8.encode(jsonEncode({'n': 'Ada Live', 'e': 'ada@example.com', 'f': f, 'ua': ua})), view: true);
        final posted = await plain('POST', view.base.replace(path: '${view.base.path}/view'), json: {'v': v});
        expect(posted.status, 200, reason: '${posted.json}');
      }
      final mineNow = await rooms.refresh(filesBase: access.base, signer: access.signer);
      final listed = mineNow.singleWhere((l) => l.id == link.id);
      expect([listed.views, listed.open, listed.title, listed.files.map((f) => f.name).toList()], [2, true, 'Project Lantern', ['Seed memo.txt', 'Logo.png']]);
      final views = await rooms.views(listed, filesBase: access.base, signer: access.signer);
      expect(views.map((v) => (v.who, v.file, v.browser)).toList(), [('Ada Live · ada@example.com', 0, 'Chrome on Mac'), ('Ada Live · ada@example.com', null, 'Chrome on Mac')]);
      // Only its maker: a member of the space on another relay can't read its views or turn it off.
      final samViews = await signedFiles(access.base, 'GET', '/share/${link.id}/views', sam.signer);
      expect(samViews.status, HttpStatus.forbidden);
      final samOff = await signedFiles(access.base, 'PATCH', '/share/${link.id}', sam.signer, json: {'revoked': true});
      expect(samOff.status, HttpStatus.forbidden);
      expect((await plain('GET', view.base)).status, 200, reason: 'still open');

      // Turned off: the viewer is told so, the files and a view are refused; turned on again, it opens.
      await rooms.change(listed, filesBase: access.base, signer: access.signer, on: false);
      final off = await plain('GET', view.base);
      expect([off.status, off.json?['gone']], [HttpStatus.gone, 'revoked']);
      expect((await plain('GET', view.base.replace(path: '${view.base.path}/blob/${files[0]['b']}'))).status, HttpStatus.gone);
      expect((await plain('POST', view.base.replace(path: '${view.base.path}/view'), json: {'v': dealSeal(view.key, utf8.encode('{}'), view: true)})).status, HttpStatus.gone);
      expect(rooms.links!.singleWhere((l) => l.id == link.id).gone, 'revoked');
      await rooms.change(rooms.links!.singleWhere((l) => l.id == link.id), filesBase: access.base, signer: access.signer, on: true);
      expect((await plain('GET', view.base)).status, 200);

      // Run out: its end set in the past (as a link a day old is), the viewer is told it ran out.
      final ended = await signedFiles(access.base, 'PATCH', '/share/${link.id}', maya.signer, json: {'expires': DateTime.now().millisecondsSinceEpoch - 1000});
      expect(ended.status, 200, reason: '${ended.json}');
      final out = await plain('GET', view.base);
      expect([out.status, out.json?['gone']], [HttpStatus.gone, 'expired']);
      final again = await rooms.refresh(filesBase: access.base, signer: access.signer);
      expect(again.singleWhere((l) => l.id == link.id).gone, 'expired');
      // Given a new end by the app (a week from now), open again.
      await rooms.change(again.singleWhere((l) => l.id == link.id), filesBase: access.base, signer: access.signer, life: DealLife.week);
      expect((await plain('GET', view.base)).status, 200);

      // Removed: gone from the relay and from this device's list.
      await rooms.remove(rooms.links!.singleWhere((l) => l.id == link.id), filesBase: access.base, signer: access.signer);
      expect((await plain('GET', view.base)).status, HttpStatus.notFound);
      expect((await rooms.refresh(filesBase: access.base, signer: access.signer)).where((l) => l.id == link.id), isEmpty);
      for (final f in [m, p, notShared]) {
        expect(await a.delete(space, a.of(space).files[f.id]!), isTrue);
      }
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));

    // "Unshared": a Files space has no list of who may read it on the relay (its token is its seed's), so taking
    // someone out is the circle's keys turning over (D10, test/files_space_test.dart 'in a circle, under its keys'):
    // the one put out still reaches the log on the relay but opens nothing written after.
    test('in a circle, under its keys: a member put out, holding the seed, reads nothing written after', () async {
      final eve = KeysSigner(NetKeys.generate());
      final circles = Circles.forTest(signer: maya.signer, route: _LocalRoute(maya.id));
      addTearDown(circles.clear);
      final c = (await circles.make(name: 'Book club'))!;
      final inCircle = VoiceChannel(seed: space.seed, name: space.name, kind: SpaceKind.files, owner: space.owner, circle: c.seed);
      final mayaKeys = CircleKeys.fresh(), samKeys = CircleKeys.fresh(), eveKeys = CircleKeys.fresh();
      Future<CircleInbox> inboxOf(CircleKeys k, NetSigner who) async => CircleKeys.inboxOf(c.seed, who.id, await k.inboxSaid(c.seed, who))!;
      final one = (await mayaKeys.rotate(c, maya.signer, [await inboxOf(samKeys, sam.signer), await inboxOf(eveKeys, eve)]))!;
      expect(samKeys.take(c, sam.id, one.single), isTrue);
      expect(eveKeys.take(c, eve.id, one.single), isTrue);
      final ma = device(maya, 'Maya')..circleKeys = mayaKeys;
      final sa = device(sam, 'Sam')..circleKeys = samKeys;
      final ev = FilesStore.forTest(base: filesBaseFor(relay('ewr')), signer: eve, data: Directory('${dir.path}/Eve'), name: 'Eve')..circleKeys = eveKeys;
      stores.add(ev);
      ma.upload(inCircle, [fileOf('before.txt', bytesOf(3000, 8)).path]);
      final before = await uploaded(ma, inCircle, 'before.txt');
      await ev.open(inCircle);
      expect(ev.of(inCircle).files.containsKey(before.id), isTrue, reason: 'Eve is in');
      // Eve put out: a new key, handed to Sam only.
      final two = (await mayaKeys.rotate(c, maya.signer, [await inboxOf(samKeys, sam.signer)]))!;
      expect(samKeys.take(c, sam.id, two.single), isTrue);
      ma.upload(inCircle, [fileOf('after.txt', bytesOf(4000, 9)).path]);
      final after = await uploaded(ma, inCircle, 'after.txt');
      await sa.open(inCircle);
      expect(sa.of(inCircle).files.keys, containsAll([before.id, after.id]));
      expect(await File(await sa.fetch(inCircle, sa.of(inCircle).files[after.id]!)).readAsBytes(), bytesOf(4000, 9));
      await ev.of(inCircle).refresh();
      expect(ev.of(inCircle).error, isNull, reason: 'the relay still answers her (the seed is the token)');
      expect(ev.of(inCircle).files.containsKey(after.id), isFalse, reason: 'written after she was put out: not opened');
      expect(ev.of(inCircle).log.last.op, isNull, reason: 'the entry is there, sealed under a key she was never handed');
      expect(ev.of(inCircle).waitingForKey, isFalse);
      for (final f in [before, after]) {
        expect(await ma.delete(inCircle, ma.of(inCircle).files[f.id]!), isTrue);
      }
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 3)));
  });

  // GMFB-38, on the real relay: two computers of one account, each with a folder kept in step with My files (the
  // account's drive, lib/files/drive.dart), which both sign as the drive's own key.
  group('folder sync: two devices of one account keep a folder the same through My files', () {
    late Directory tmp;
    late FilesStore laptop, desktop;
    late VoiceChannel drive;
    // The clock a pass reads: an hour on, so files just written are not taken as still being written.
    const ahead = Duration(hours: 1);

    setUpAll(() async {
      tmp = Directory(Directory.systemTemp.createTempSync('uplink-live-sync').resolveSymbolicLinksSync());
      final mine = NetCrypto.randomBytes(32);
      drive = Drive.channelOf(mine);
      final [l, d] = await Future.wait([LiveInstall.up(relay('lhr')), LiveInstall.up(relay('ams'))]);
      laptop = FilesStore.forTest(base: filesBaseFor(l.relay), signer: l.signer, data: Directory('${tmp.path}/app-laptop'), name: 'Laptop');
      desktop = FilesStore.forTest(base: filesBaseFor(d.relay), signer: d.signer, data: Directory('${tmp.path}/app-desktop'), name: 'Desktop');
    });

    tearDownAll(() async {
      try {
        final access = laptop.dealAccess(drive);
        if (access != null) {
          for (final f in [...laptop.of(drive).files.values]) {
            await laptop.delete(drive, f);
          }
          final gone = await signedFiles(access.base, 'DELETE', '${access.base.path}/${access.space}', KeysSigner(Drive.keysOf(drive.seed)), token: access.token);
          print('drive removed: ${gone.status} ${gone.json}');
        }
      } catch (e) {
        print('drive not removed: $e');
      }
      await laptop.clear();
      await desktop.clear();
      tmp.deleteSync(recursive: true);
    });

    test('added, changed and removed on either side, the other follows; a removal is set aside, never deleted', () async {
      expect(Drive.isDrive(drive), isTrue);
      String folder(String name) => FolderSyncEngine.resolve((Directory('${tmp.path}/$name')..createSync()).path)!;
      final rootL = folder('Laptop folder'), rootD = folder('Desktop folder');
      FolderSyncEngine engine(String root, FilesStore store, String name) =>
          FolderSyncEngine(root: root, drive: StoreDrive(store, drive), state: SyncState(File('${tmp.path}/app-$name/sync.json')), now: () => DateTime.now().add(ahead));
      Future<SyncReport> pass(String root, FilesStore store, String name) async {
        final t0 = DateTime.now();
        final r = await engine(root, store, name).run();
        print('$name pass: ${r.line} (${DateTime.now().difference(t0).inMilliseconds} ms)');
        expect(r.stopped, isNull, reason: '$name: ${r.stopped}');
        expect(r.skipped, isEmpty, reason: '$name: ${r.skipped}');
        return r;
      }

      void write(String root, String path, String text) => File('$root/$path')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(text);
      List<String> paths(String root) => [
            for (final e in Directory(root).listSync(recursive: true, followLinks: false))
              if (e is File && !e.path.substring(root.length + 1).startsWith('.')) e.path.substring(root.length + 1),
          ]..sort();

      write(rootL, 'notes.txt', 'one');
      write(rootL, 'Trip/Day 2/plan.md', 'two');
      expect((await pass(rootL, laptop, 'laptop')).up, 2);
      final down = await pass(rootD, desktop, 'desktop');
      expect(down.down, 2);
      expect(paths(rootD), ['Trip/Day 2/plan.md', 'notes.txt']);
      expect(File('$rootD/Trip/Day 2/plan.md').readAsStringSync(), 'two');

      // Changed on the desktop: the newer replaces the older in the drive, and comes down on the laptop.
      write(rootD, 'notes.txt', 'one, then more');
      expect((await pass(rootD, desktop, 'desktop')).up, 1);
      await desktop.of(drive).refresh();
      expect(desktop.of(drive).files.values.where((f) => f.name == 'notes.txt'), hasLength(1), reason: 'the older copy was removed from the drive');
      expect((await pass(rootL, laptop, 'laptop')).down, 1);
      expect(File('$rootL/notes.txt').readAsStringSync(), 'one, then more');

      // Removed on the laptop: removed from the drive, and on the desktop moved into .ghost-deleted, never deleted.
      File('$rootL/Trip/Day 2/plan.md').deleteSync();
      expect((await pass(rootL, laptop, 'laptop')).deletedThere, 1);
      expect((await pass(rootD, desktop, 'desktop')).removedHere, 1);
      expect(paths(rootD), ['notes.txt']);
      expect(File('$rootD/${FolderSyncEngine.binName}/Trip/Day 2/plan.md').readAsStringSync(), 'two', reason: 'set aside, not deleted');

      // In step: a pass on each moves nothing.
      expect((await pass(rootL, laptop, 'laptop')).moved, 0);
      expect((await pass(rootD, desktop, 'desktop')).moved, 0);
      expect(paths(rootL), paths(rootD));
    }, skip: unlessLive, timeout: const Timeout(Duration(minutes: 4)));
  });
}
