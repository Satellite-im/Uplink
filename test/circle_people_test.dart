import 'dart:io';
import 'dart:typed_data';


import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/files/file_kinds.dart';
import 'package:ghost_messaging/files/files_model.dart';
import 'package:ghost_messaging/files/files_store.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart' show KeysSigner, RoomEvent;
import 'package:ghost_messaging/ui/circles/new_circle.dart';
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// A circle's members (Matt, 2026-11-18: "I still don't see memebers i added in the members list on mobile even though
/// they are posting files"): whoever added a file is one, and everyone once seen stays one after they have gone.
void main() {
  test('someone who only added a file is a member, and is still one when the file list is not at hand', () {
    final dir = Directory.systemTemp.createTempSync('ghost-circle-people');
    addTearDown(() => dir.deleteSync(recursive: true));
    final me = KeysSigner(NetKeys.generate());
    final had = FilesStore.instance;
    FilesStore.instance = FilesStore.forTest(base: null, signer: me, data: dir);
    addTearDown(() => FilesStore.instance = had);
    final c = Circle(
      seed: 'c' * 64,
      owner: '',
      manifest: CircleManifest(owner: '', version: 1, name: 'Night Owls', spaces: [CircleSpace(seed: 'd' * 64, name: 'Drop', kind: SpaceKind.files)]),
    );
    final drop = c.channels.single;
    FilesStore.instance.put(drop, [
      SpaceFile(id: '1' * 32, name: 'cat.heic', size: 10, mime: FileKind.mimeOf('cat.heic'), sha: '', key: Uint8List(32), prefix: Uint8List(8), by: 'kevin1', byName: 'Kevin', at: 1),
    ]);
    expect(circlePeople(c).map((p) => p.name), contains('Kevin'));
    // The list of files gone from this device (another start of the app, before it is read): Kevin is still a member.
    FilesStore.instance = FilesStore.forTest(base: null, signer: me, data: Directory('${dir.path}/other'));
    expect(circlePeople(c).map((p) => p.name), contains('Kevin'));
  });

  test('someone of another circle in a blend is listed while it lasts, and gone with it', () async {
    final keys = NetKeys.generate();
    final circles = Circles.instance;
    addTearDown(() async {
      Voice.instance.clearHangouts();
      await circles.clear();
    });
    final lounge = CircleSpace(seed: 'b' * 64, name: 'Lounge', kind: SpaceKind.text).withBlendHost(BlendHost.fresh());
    final blended = Circle(seed: 'a' * 64, owner: '', manifest: CircleManifest(owner: '', version: 1, name: 'Night Owls', spaces: [lounge]));
    circles.join(blended);
    final ch = blended.channels.single;
    expect(ch.blend, isTrue);
    const rockets = BlendTag(id: '0123456789ab', name: 'Rockets', hue: 'coral');
    final store = MemoryHangoutStore()
      ..keepMessages(ch.chatRoom, [
        const HangoutMessage(id: '1', from: 'ava1', name: 'Ava', text: 'hi', at: 1, circle: BlendTag(id: blendHostId, name: 'Night Owls')),
        const HangoutMessage(id: '2', from: 'ben1', name: 'Ben', text: 'hello from Rockets', at: 2, circle: rockets),
      ]);
    Voice.instance.putHangout(HangoutRoom(channel: ch, route: _NoRoute(keys.id), name: 'Me', signer: KeysSigner(keys), store: store));

    expect(circlePeople(circles.bySeed(blended.seed)!).map((p) => p.name), containsAll(['Ava', 'Ben']), reason: 'in the blend now');
    expect(circles.seenIn(blended).keys, contains('ava1'));
    expect(circles.seenIn(blended).keys, isNot(contains('ben1')), reason: 'not kept as one of its own');

    // An earlier build kept Ben as seen; then the blend ended, its messages kept, the space the host's alone again.
    circles.noteSeen(blended, {'ben1': 'Ben'});
    final ended = Circle(seed: blended.seed, owner: '', manifest: CircleManifest(owner: '', version: 1, name: 'Night Owls', spaces: [lounge.withBlendHost(null)]));
    expect(ended.channels.single.blend, isFalse);
    final names = circlePeople(ended).map((p) => p.name);
    expect(names, contains('Ava'));
    expect(names, isNot(contains('Ben')), reason: 'the blend ended: no longer listed');
    expect(circles.seenIn(blended).keys, isNot(contains('ben1')), reason: 'and no longer kept as seen');
    expect(circles.seenIn(blended).keys, contains('ava1'));
  });
}

class _NoRoute implements VoiceRoute {
  _NoRoute(this.me);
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
