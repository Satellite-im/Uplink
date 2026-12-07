// A circle's Files space told to the relay as its circle's (docs/CIRCLE_RELAYS.md, section 5; Matt, 2026-12-06: "my
// relay is connected offering 30gb to both spaces but they still say they only have 5gb of storage"): the owner's app
// names the circle by its room's hash as it opens the space (FilesApi.ensure), and the relay adds what the circle's
// relays give it to the space's limit. Anyone else naming a circle changes nothing.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/files/files_api.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/file_seal.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_relay/circle_relays.dart';
import 'package:ghost_relay/files.dart';
import 'package:ghost_relay/relay.dart';

/// A circle relay link with one relay for [room], given [share] by the circle owned by [owner] (a hub id).
class _Link implements CircleRelayLink {
  _Link(this.circle, this.owner, this.share);
  final String circle, owner;
  final int share;

  @override
  List<CircleRelayOffer> relaysFor(String r) => r == circle ? [CircleRelayOffer(relay: '7' * 32, owner: owner, disk: share)] : const [];

  @override
  Future<ChunkRoom> room(String relay, String r) async => r == circle ? ChunkRoom(ChunkStatus.ok, left: share, share: share) : const ChunkRoom(ChunkStatus.full);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  const quota = 5 << 30, given = 30 << 30;
  final maya = KeysSigner(NetKeys.generate()), theo = KeysSigner(NetKeys.generate());
  final owner = NetCrypto.hex(maya.publicKey);
  // The circle's room hash, as lib/files/files_store.dart sends it.
  final circleRoom = NetCrypto.hex(NetCrypto.sha256('0123456789abcdef0123456789abcdef'.codeUnits));
  late Directory dir;
  late Relay relay;
  late Uri base;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ghost-files-circle');
    relay = Relay(files: Files(dir: Directory('${dir.path}/relay'), config: const FilesConfig(spaceQuota: quota), circles: _Link(circleRoom, hubIdOfKey(owner), given)));
    base = Uri.parse('http://127.0.0.1:${await relay.start(port: 0)}/files');
  });

  tearDown(() async {
    await relay.stop();
    await dir.delete(recursive: true);
  });

  FilesApi api(KeysSigner who, String seed) => FilesApi(base: base, space: FileSeal.filesRoom(seed), token: FileSeal.filesToken(seed), signer: who);

  test('the owner names the space\'s circle, and its limit grows by what the circle\'s relays give', () async {
    final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
    final a = api(maya, seed);
    expect((await a.ensure(owner: owner)).quota, quota, reason: 'no circle named: the relay\'s own limit');
    expect((await a.ensure(owner: owner, circle: circleRoom)).quota, quota + given);
    expect((await a.info()).quota, quota + given, reason: 'kept with the space');
    a.close();
  });

  test('a member naming a circle changes nothing; nor does a circle with no relays', () async {
    final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
    final m = api(maya, seed), t = api(theo, seed);
    await m.ensure(owner: owner);
    expect((await t.ensure(circle: circleRoom)).quota, quota, reason: 'only the owner says which circle a space is');
    expect((await m.ensure(owner: owner, circle: 'f' * 64)).quota, quota, reason: 'no relay holds a grant for that circle');
    m.close();
    t.close();
  });
}
