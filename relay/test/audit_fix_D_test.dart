// The audit of 2026-12-11, what was fixed in the files store, a deal room's links, the market's reports of people and
// feedback (M1, M6, L1, L2, L4, L8, L23, L26, L27, and the notes on a link's blob and on who may take a link back).
// Each test fails without its fix. Everything runs against a relay started on 127.0.0.1.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:ghost_relay/circle_relays.dart';
import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/market.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/relay.dart';
import 'package:ghost_relay/sha256.dart';
import 'package:ghost_relay/shares.dart';
import 'package:ghost_relay/replays.dart';
import 'package:test/test.dart';

class Person {
  Person(int n) : scalar = List.generate(32, (i) => (n * 31 + i * 7 + 1) & 0xff) {
    key = P256.publicOf(scalar);
  }
  final List<int> scalar;
  late final List<int> key;
  int _nonce = 1;
  String get id => hexOf(sha256(key).sublist(0, 16));
  String get keyHex => hexOf(key);

  List<int> signOver(List<int> message) {
    final nonce = sha256([...scalar, for (var i = 0; i < 8; i++) (_nonce >> (8 * i)) & 0xff, ...message]);
    _nonce++;
    return P256.sign(scalar, message, nonce);
  }

  Map<String, String> signed(String method, String path, List<int> body, {int? at, String Function(String, String, int, String) words = Files.signedWords}) {
    final time = at ?? DateTime.now().millisecondsSinceEpoch;
    return {'x-ghost-key': base64Encode(key), 'x-ghost-time': '$time', 'x-ghost-sig': base64Encode(signOver(utf8.encode(words(method, path, time, hexOf(sha256(body))))))};
  }
}

class Answer {
  Answer(this.status, this.bytes, this.headers);
  final int status;
  final List<int> bytes;
  final HttpHeaders headers;
  Map get json => jsonDecode(utf8.decode(bytes)) as Map;
}

/// From another isolate (the test and the relay share one, so a wait measured here would be held up with it): a plain
/// `GET /files`, which needs no token and no signature, every 50 ms for [ms]; the longest any of them waited, in ms.
Future<int> watch(int port, int ms) => Isolate.run(() => _poll(port, ms));

Future<int> _poll(int port, int ms) async {
  final client = HttpClient();
  Future<void> get() async {
    try {
      final res = await (await client.getUrl(Uri.parse('http://127.0.0.1:$port/files'))).close();
      await res.drain<void>();
    } catch (_) {}
  }

  // The first is this isolate's start and the connection being made: not counted.
  await get();
  final all = Stopwatch()..start();
  var worst = 0;
  while (all.elapsedMilliseconds < ms) {
    final sw = Stopwatch()..start();
    await get();
    worst = max(worst, sw.elapsedMilliseconds);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  client.close(force: true);
  return worst;
}

/// A circle relay link with no relays: enough for a space to be told which circle it is.
class NoRelays implements CircleRelayLink {
  @override
  List<CircleRelayOffer> relaysFor(String room) => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const space = '0123456789abcdef0123456789abcdef';
final token = 'b' * 64;
List<int> json(Object o) => utf8.encode(jsonEncode(o));

void main() {
  late Directory dir;
  late Relay relay;
  late int port;
  late HttpClient http;
  final maya = Person(1), sam = Person(2), eve = Person(3);

  late Files files;
  // What the relay and every signature take the time to be: the clock, moved on by [ahead].
  var ahead = Duration.zero;
  DateTime clock() => DateTime.now().add(ahead);

  Future<void> boot({FilesConfig config = const FilesConfig(), CircleRelayLink? circles, int linksASpace = 500}) async {
    files = Files(dir: Directory('${dir.path}/files'), config: config, now: clock, circles: circles);
    relay = Relay(files: files, shares: Shares(dir: Directory('${dir.path}/shares'), files: files, now: clock, mostPerSpace: linksASpace));
    port = await relay.start(port: 0);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ghost-audit-fix-D');
    ahead = Duration.zero;
    http = HttpClient();
  });
  tearDown(() async {
    http.close(force: true);
    await relay.stop();
    await dir.delete(recursive: true);
  });

  Future<Answer> call(String method, String path, {Person? as, List<int> body = const [], String? tok, Map<String, String> headers = const {}}) async {
    final req = await http.openUrl(method, Uri.parse('http://127.0.0.1:$port$path'));
    if (tok != null) req.headers.set('authorization', 'Ghost $tok');
    if (as != null) as.signed(method, path, body, at: clock().millisecondsSinceEpoch).forEach(req.headers.set);
    headers.forEach(req.headers.set);
    req.contentLength = body.length;
    req.add(body);
    final res = await req.close();
    final bytes = await res.fold<List<int>>([], (a, b) => a..addAll(b));
    return Answer(res.statusCode, bytes, res.headers);
  }

  Future<String> blobOf(List<int> data, {Person? by, String sp = space}) async {
    final p = by ?? maya;
    final id = (await call('POST', '/files/$sp/blobs', as: p, tok: token, body: json({'size': data.length}))).json['id'] as String;
    await call('PUT', '/files/$sp/blobs/$id?offset=0', as: p, tok: token, body: data);
    await call('POST', '/files/$sp/blobs/$id/done', as: p, tok: token);
    return id;
  }


  /// A roster of [owner]'s at version [v] signed by them, naming [admins] with [grants], as a DELETE's body.
  List<int> rosterOf(Person owner, int v, {Map<String, String> admins = const {}, Map<String, String> grants = const {}, Map<String, String> others = const {}}) {
    final signed = utf8.encode('ghost-hangout roster|${jsonEncode({'o': owner.keyHex, 'v': v, 'by': owner.id, 'k': owner.keyHex, 'a': {...admins, ...others}, 'g': grants})}');
    return json({'roster': {'r': base64Encode(signed), 's': hexOf(owner.signOver(signed))}});
  }

  test('M1: a roster is asked what costs nothing first, a refused one is remembered, and a checked signature is not checked again', () async {
    await boot();
    expect((await call('PUT', '/files/$space', as: eve, tok: token, body: json({'owner': eve.keyHex}))).status, HttpStatus.created);
    final b = await blobOf(List.filled(64, 1), by: eve);
    Future<Answer> ask(List<int> roster) => call('DELETE', '/files/$space/blobs/$b', as: sam, tok: token, body: roster);
    final admins = {for (var i = 0; i < 64; i++) 'a$i': 'admin'};
    final junk = {for (final id in admins.keys) id: 'ab' * 64};

    // Version 2 is believed (one signature: nobody is admin in it), and lets Sam remove nothing.
    var a = await ask(rosterOf(eve, 2));
    expect(a.status, HttpStatus.forbidden);
    expect(a.json['err'], contains('roles'));
    expect(files.rosterSignaturesChecked, 1);

    // An older one naming 64 admins: refused as older, with no signature checked. Before, all of it was checked first
    // (and its grants being nonsense, it was answered "isn't signed").
    a = await ask(rosterOf(eve, 1, admins: admins, grants: junk));
    expect(a.status, HttpStatus.forbidden);
    expect(a.json['err'], contains('older'));
    expect(files.rosterSignaturesChecked, 1);

    // A newer one whose grants don't check out: its author's signature and the first grant are checked, and it is
    // refused; sent again, the very same bytes, it is refused with nothing checked.
    final bad = rosterOf(eve, 3, admins: admins, grants: junk);
    a = await ask(bad);
    expect(a.status, HttpStatus.forbidden);
    expect(a.json['err'], contains('signed'));
    expect(files.rosterSignaturesChecked, 3);
    a = await ask(bad);
    expect(a.status, HttpStatus.forbidden);
    expect(a.json['err'], contains('signed'));
    expect(files.rosterSignaturesChecked, 3);

    // Two admins with real grants at version 3 (three signatures), then version 4 naming the same two: only the new
    // roster's own signature is checked, the owner's grants having checked out already.
    final two = {'a0': 'admin', 'a1': 'admin'};
    final grants = {for (final id in two.keys) id: hexOf(eve.signOver(utf8.encode('ghost-hangout admin|${eve.keyHex}|$id')))};
    a = await ask(rosterOf(eve, 3, admins: two, grants: grants));
    expect(a.json['err'], contains('roles'));
    expect(files.rosterSignaturesChecked, 6);
    a = await ask(rosterOf(eve, 4, admins: two, grants: grants));
    expect(a.json['err'], contains('roles'));
    expect(files.rosterSignaturesChecked, 7);
    // Still what it was for a moderator: a roster that lets Sam remove files does.
    final lets = utf8.encode('ghost-hangout roster|${jsonEncode({'o': eve.keyHex, 'v': 5, 'by': eve.id, 'k': eve.keyHex, 'roles': [{'id': 'admin', 'r': 30, 'p': ['manageFiles']}, {'id': 'moderator', 'r': 20, 'p': ['manageFiles']}, {'id': 'member', 'r': 10, 'p': []}], 'a': {sam.id: 'moderator'}, 'g': {}})}');
    final other = await blobOf(List.filled(64, 2), by: maya);
    a = await call('DELETE', '/files/$space/blobs/$other', as: sam, tok: token, body: json({'roster': {'r': base64Encode(lets), 's': hexOf(eve.signOver(lets))}}));
    expect(a.status, HttpStatus.ok);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('M1: while a 64-admin roster\'s signatures are checked, the rest of the relay is answered in between', () async {
    await boot();
    expect((await call('PUT', '/files/$space', as: eve, tok: token, body: json({'owner': eve.keyHex}))).status, HttpStatus.created);
    final b = await blobOf(List.filled(64, 1), by: eve);
    final admins = {for (var i = 0; i < 64; i++) 'a$i': 'admin'};
    final grants = {for (final id in admins.keys) id: hexOf(eve.signOver(utf8.encode('ghost-hangout admin|${eve.keyHex}|$id')))};
    final roster = rosterOf(eve, 1, admins: admins, grants: grants);
    final watching = watch(port, 4000);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final sw = Stopwatch()..start();
    final a = await call('DELETE', '/files/$space/blobs/$b', as: sam, tok: token, body: roster);
    final took = sw.elapsedMilliseconds;
    final waited = await watching;
    expect(a.status, HttpStatus.forbidden);
    expect(a.json['err'], contains('roles'));
    expect(files.rosterSignaturesChecked, 65);
    // ignore: avoid_print
    print('M1: 65 signatures checked in $took ms; meanwhile a plain GET from elsewhere waited $waited ms at most');
    expect(waited * 1.5, lessThan(took), reason: 'everyone else waited the whole roster out before');
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('L26: the token and the limits by address come before the signature, and a place whose signatures keep failing is not checked again that minute', () async {
    await boot();
    expect((await call('PUT', '/files/$space', as: maya, tok: token, body: json({'owner': maya.keyHex}))).status, HttpStatus.created);
    final b = await blobOf(List.filled(16, 1));
    Map<String, String> nonsense() => {'x-ghost-key': base64Encode(eve.key), 'x-ghost-time': '${clock().millisecondsSinceEpoch}', 'x-ghost-sig': base64Encode(List.generate(64, (i) => i + 1))};
    // Another token for a space that is there: no such space, whatever was signed (401 before, after a signature check).
    expect((await call('PUT', '/files/$space', tok: 'c' * 64, body: json({}), headers: nonsense())).status, HttpStatus.notFound);
    // A link for a space whose token this isn't: refused for that (401 before).
    expect((await call('POST', '/share', tok: 'c' * 64, body: json({'space': space, 'blobs': [b], 'manifest': 'm', 'expires': 0}), headers: nonsense())).status, HttpStatus.forbidden);
    // Thirty signatures that fail, then the place is told to slow down, unchecked; an honest signature from there waits
    // out the minute too.
    for (var i = 0; i < 30; i++) {
      expect((await call('POST', '/files/$space/log', tok: token, body: [i], headers: nonsense())).status, HttpStatus.unauthorized);
    }
    expect((await call('POST', '/files/$space/log', tok: token, body: [99], headers: nonsense())).status, HttpStatus.tooManyRequests);
    expect((await call('POST', '/files/$space/log', as: maya, tok: token, body: [1])).status, HttpStatus.tooManyRequests);
    ahead = const Duration(minutes: 1);
    expect((await call('POST', '/files/$space/log', as: maya, tok: token, body: [1])).status, HttpStatus.ok);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('L27: a full list of requests already taken forgets the flooding place\'s oldest, and refuses nobody', () {
    final list = Replays(most: 10, shares: 5, keep: const Duration(minutes: 20));
    list.add('honest', '192.0.2.1', 1000);
    for (var i = 0; i < 50; i++) {
      list.add('flood $i', '198.51.100.7', 1000 + i);
    }
    expect(list.has('honest'), isTrue);
    expect(list.has('flood 49'), isTrue);
    expect(list.has('flood 0'), isFalse);
    expect(list.length, 3, reason: 'one place holds a fifth of it at most');
    // Five places fill it; a sixth is still taken, and the fullest gives up its oldest.
    for (var p = 0; p < 6; p++) {
      for (var i = 0; i < 2; i++) {
        list.add('p$p $i', '203.0.113.$p', 2000 + p);
      }
    }
    expect(list.length, 10);
    expect(list.has('p5 1'), isTrue);
    expect(list.has('honest'), isTrue);
    // And each goes once its signature could no longer be taken.
    list.prune(1000 + const Duration(minutes: 20).inMilliseconds + 1);
    expect(list.has('honest'), isFalse);
  });

  test('M6: links are counted against their space, go with it when its owner removes it, and its owner can take one back', () async {
    await boot(linksASpace: 3);
    expect((await call('PUT', '/files/$space', as: maya, tok: token, body: json({'owner': maya.keyHex}))).status, HttpStatus.created);
    final b = await blobOf(List.filled(16, 1));
    final ids = <String>[];
    for (var i = 0; i < 3; i++) {
      final a = await call('POST', '/share', as: Person(40 + i), tok: token, body: json({'space': space, 'blobs': [b], 'manifest': 'A' * 1000, 'expires': 0}));
      expect(a.status, HttpStatus.created);
      ids.add(a.json['id'] as String);
    }
    expect(relay.shares!.bytes, 3000);
    // A fourth, from a fresh key: the space has as many as it may.
    expect((await call('POST', '/share', as: Person(50), tok: token, body: json({'space': space, 'blobs': [b], 'manifest': 'A', 'expires': 0}))).status, HttpStatus.tooManyRequests);
    // A view counts too.
    expect((await call('POST', '/share/${ids[1]}/view', body: json({'v': base64Encode(List.filled(30, 7))}))).status, HttpStatus.ok);
    expect(relay.shares!.bytes, 3040);
    // The space's owner takes back a link someone else made; a stranger can't.
    expect((await call('DELETE', '/share/${ids[0]}', as: eve)).status, HttpStatus.forbidden);
    expect((await call('DELETE', '/share/${ids[0]}', as: maya)).status, HttpStatus.ok);
    expect(relay.shares!.count, 2);
    // The space removed by its owner: its links go, from memory and from the disk.
    expect((await call('DELETE', '/files/$space', as: maya, tok: token)).status, HttpStatus.ok);
    expect(relay.shares!.count, 0);
    expect(relay.shares!.bytes, 0);
    expect(Directory('${dir.path}/shares').listSync(), isEmpty);
    expect((await call('GET', '/share/${ids[2]}')).status, HttpStatus.notFound);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('M6: a link that ran out ninety days ago is let go; one whose space this relay doesn\'t hold is kept', () async {
    await boot();
    expect((await call('PUT', '/files/$space', as: maya, tok: token, body: json({'owner': maya.keyHex}))).status, HttpStatus.created);
    final b = await blobOf(List.filled(16, 1));
    final soon = clock().millisecondsSinceEpoch + 60000;
    final ran = (await call('POST', '/share', as: sam, tok: token, body: json({'space': space, 'blobs': [b], 'manifest': 'A', 'expires': soon}))).json['id'] as String;
    final stays = (await call('POST', '/share', as: sam, tok: token, body: json({'space': space, 'blobs': [b], 'manifest': 'A', 'expires': 0}))).json['id'] as String;
    // A relay that comes up without the space (its folder unreadable, say) keeps every link to it.
    await relay.stop();
    await Directory('${dir.path}/files/$space').rename('${dir.path}/aside');
    await boot();
    expect(relay.shares!.count, 2);
    await relay.stop();
    await Directory('${dir.path}/aside').rename('${dir.path}/files/$space');
    ahead = const Duration(days: 91);
    await boot();
    expect(relay.shares!.count, 1);
    expect((await call('GET', '/share/$ran')).status, HttpStatus.notFound);
    expect((await call('GET', '/share/$stays')).status, HttpStatus.ok);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('L1: once someone has opened a space naming its owner, nobody else can name themselves its owner', () async {
    await boot();
    // Sam, a member, opens it first and says whose it is, as every app does.
    var a = await call('PUT', '/files/$space', as: sam, tok: token, body: json({'owner': maya.keyHex}));
    expect(a.status, HttpStatus.created);
    expect(a.json['owner'] ?? '', '');
    // Eve has the token and names herself: she became its owner before, and could remove it.
    a = await call('PUT', '/files/$space', as: eve, tok: token, body: json({'owner': eve.keyHex}));
    expect(a.json['owner'] ?? '', '');
    expect((await call('DELETE', '/files/$space', as: eve, tok: token)).status, HttpStatus.forbidden);
    // Its owner opens it, and is.
    a = await call('PUT', '/files/$space', as: maya, tok: token, body: json({'owner': maya.keyHex}));
    expect(a.json['owner'], maya.keyHex);
    // And what was said first is kept across a restart.
    const other = 'fedcba9876543210fedcba9876543210';
    expect((await call('PUT', '/files/$other', as: sam, tok: token, body: json({'owner': maya.keyHex}))).status, HttpStatus.created);
    await relay.stop();
    await boot();
    a = await call('PUT', '/files/$other', as: eve, tok: token, body: json({'owner': eve.keyHex}));
    expect(a.json['owner'] ?? '', '');
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('M3, the files store\'s side: a circle room\'s owner is the owner of the space that named the room first', () async {
    await boot(circles: NoRelays());
    final room = hexOf(sha256(utf8.encode('the circle\'s room')));
    expect(files.ownerOfCircleRoom(room), '');
    // A member can't say which circle a space is: only its owner.
    expect((await call('PUT', '/files/$space', as: sam, tok: token, body: json({'owner': maya.keyHex, 'circle': room}))).status, HttpStatus.created);
    expect(files.ownerOfCircleRoom(room), '');
    expect((await call('PUT', '/files/$space', as: maya, tok: token, body: json({'owner': maya.keyHex, 'circle': room}))).status, HttpStatus.ok);
    expect(files.ownerOfCircleRoom(room), maya.id);
    // A stranger, without the space's token, makes a space of their own and has it name the same room.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    const theirs = 'fedcba9876543210fedcba9876543210';
    expect((await call('PUT', '/files/$theirs', as: eve, tok: 'e' * 64, body: json({'owner': eve.keyHex, 'circle': room}))).status, HttpStatus.created);
    expect(files.ownerOfCircleRoom(room), maya.id);
    expect(files.ownerOfCircleRoom(hexOf(sha256(utf8.encode('another')))), '');
    // The same after a restart; and with the circle's own space removed, the stranger's is all there is.
    await relay.stop();
    await boot(circles: NoRelays());
    expect(files.ownerOfCircleRoom(room), maya.id);
    expect((await call('DELETE', '/files/$space', as: maya, tok: token)).status, HttpStatus.ok);
    expect(files.ownerOfCircleRoom(room), eve.id);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('L2: a space\'s list someone filled is emptied by its owner, and only by its owner', () async {
    await boot(config: const FilesConfig(maxOps: 3));
    expect((await call('PUT', '/files/$space', as: maya, tok: token, body: json({'owner': maya.keyHex}))).status, HttpStatus.created);
    for (var i = 0; i < 3; i++) {
      expect((await call('POST', '/files/$space/log', as: eve, tok: token, body: [i + 1])).status, HttpStatus.ok);
    }
    expect((await call('POST', '/files/$space/log', as: maya, tok: token, body: [9])).status, HttpStatus.insufficientStorage);
    expect((await call('DELETE', '/files/$space/log', as: eve, tok: token)).status, HttpStatus.forbidden);
    expect((await call('DELETE', '/files/$space/log', as: maya, tok: token)).status, HttpStatus.ok);
    final info = (await call('GET', '/files/$space', tok: token)).json;
    expect(info['seq'], 0);
    expect(info['used'], 0);
    final a = await call('POST', '/files/$space/log', as: maya, tok: token, body: [9]);
    expect(a.status, HttpStatus.ok);
    expect(a.json['seq'], 1);
    expect(((await call('GET', '/files/$space/log?after=0', tok: token)).json['ops'] as List).length, 1);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('L8: a full store takes back room promised to an upload that has had no byte for an hour', () async {
    await boot(config: const FilesConfig(total: 1000));
    expect((await call('PUT', '/files/$space', as: maya, tok: token, body: json({'owner': maya.keyHex}))).status, HttpStatus.created);
    final held = (await call('POST', '/files/$space/blobs', as: eve, tok: token, body: json({'size': 900}))).json['id'] as String;
    expect((await call('PUT', '/files/$space/blobs/$held?offset=0', as: eve, tok: token, body: [1])).status, HttpStatus.ok);
    expect((await call('POST', '/files/$space/blobs', as: maya, tok: token, body: json({'size': 200}))).status, HttpStatus.insufficientStorage);
    // Half an hour on it is still being waited for; after the hour its room goes to whoever asks.
    ahead = const Duration(minutes: 30);
    expect((await call('POST', '/files/$space/blobs', as: maya, tok: token, body: json({'size': 200}))).status, HttpStatus.insufficientStorage);
    ahead = const Duration(minutes: 61);
    expect((await call('POST', '/files/$space/blobs', as: maya, tok: token, body: json({'size': 200}))).status, HttpStatus.created);
    expect((await call('GET', '/files/$space/blobs/$held/state', tok: token)).status, HttpStatus.notFound);
    expect(files.used, 200);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('a link\'s blob says itself that it is a download and no page; what is kept is the relay\'s user\'s alone (L23)', () async {
    await boot();
    expect((await call('PUT', '/files/$space', as: maya, tok: token, body: json({'owner': maya.keyHex}))).status, HttpStatus.created);
    final b = await blobOf(utf8.encode('<script>alert(1)</script>'));
    final id = (await call('POST', '/share', as: maya, tok: token, body: json({'space': space, 'blobs': [b], 'manifest': 'm', 'expires': 0}))).json['id'] as String;
    for (final a in [await call('GET', '/share/$id/blob/$b'), await call('GET', '/files/$space/blobs/$b', tok: token)]) {
      expect(a.status, HttpStatus.ok);
      expect(a.headers.value('content-disposition'), 'attachment');
      expect(a.headers.value('content-security-policy'), "default-src 'none'; sandbox");
      expect(a.headers.value('x-content-type-options'), 'nosniff');
      expect(a.headers.contentType?.mimeType, 'application/octet-stream');
    }
    if (!Platform.isWindows) {
      expect(Directory('${dir.path}/files').statSync().mode & 0x1ff, 0x1c0);
      await relay.stop();
      await boot();
      expect(Directory('${dir.path}/shares').statSync().mode & 0x1ff, 0x1c0);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('L4: a flood of reports from throwaway keys pushes out its own, and every real report waiting stays', () async {
    var now = DateTime.utc(2026, 12, 11, 12);
    final admin = Person(5);
    final market = Market(
      dir: Directory('${dir.path}/market'),
      ownsName: (_, _) => false,
      whoOf: (_) => null,
      adminSignedIn: (id, {Duration within = const Duration(hours: 8)}) => id == admin.id,
      claimedOn: (_) => null,
      // Every request counts as signed: the queue is what is asked about.
      verify: (_, _, _) => true,
      now: () => now,
    );
    relay = Relay(market: market);
    port = await relay.start(port: 0);
    List<int> keyOf(int n) => [2, ...sha256([n, n >> 8, 5])];
    Future<Answer> ask(String method, String path, List<int> key, String address, [Object? body]) {
      now = now.add(const Duration(milliseconds: 120));
      final bytes = body == null ? const <int>[] : json(body);
      return call(method, path, body: bytes, headers: {
        'x-forwarded-for': address,
        'x-ghost-key': base64Encode(key),
        'x-ghost-time': '${now.millisecondsSinceEpoch}',
        'x-ghost-sig': base64Encode(List.filled(64, 1)),
        if (body != null) Files.bodyShaHeader: hexOf(sha256(bytes)),
        if (body != null) Files.bodyLengthHeader: '${bytes.length}',
      });
    }

    String sealed(int n) => base64Encode(List.generate(96, (i) => (n + i) & 0xff));
    // Five real reports, from five people at five addresses.
    for (var i = 0; i < 5; i++) {
      expect((await ask('POST', '/market/abuse', keyOf(1000 + i), '192.0.2.$i', {'sealed': sealed(i)})).status, 201);
    }
    // Then 150 of nothing, within the hour: thirty throwaway keys, five each (a key's hour), ten addresses (15 each).
    for (var k = 0; k < 30; k++) {
      for (var i = 0; i < Market.abuseByKeyAnHour; i++) {
        expect((await ask('POST', '/market/abuse', keyOf(k), '198.51.100.${k % 10}', {'sealed': sealed(100 + k * 5 + i)})).status, 201);
      }
    }
    final list = (await ask('GET', '/market/abuse', admin.key, '203.0.113.1')).json['reports'] as List;
    expect(list.length, Market.abuseKept);
    final kept = {for (final r in list) (r as Map)['sealed']};
    expect([for (var i = 0; i < 5; i++) kept.contains(sealed(i))], everyElement(isTrue), reason: 'each real report came alone from its address; the flood\'s ten addresses pushed out their own');
  }, timeout: const Timeout(Duration(minutes: 3)));

}
