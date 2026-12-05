import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/files/deal_link.dart';
import 'package:ghost_messaging/files/files_api.dart';
import 'package:ghost_messaging/files/files_model.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/file_seal.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';

/// A deal room's link on a relay that is really there (relay/lib/shares.dart, lib/files/deal_link.dart), for the
/// viewer (site/d/) to open:
///
///     flutter test tool/net/live_deal_test.dart --dart-define=FILES=http://127.0.0.1:8799/files --dart-define=OUT=/tmp/deal.txt
///
/// Makes a Files space, seals two files into it as the app does (lib/net/file_seal.dart, a small chunk size so a file
/// is several chunks), makes a link to both that asks who's viewing, and writes the link to OUT. Run again with
/// `--dart-define=VIEWS=1` to read back who opened the link written there.
const files = String.fromEnvironment('FILES');
const out = String.fromEnvironment('OUT');
const readViews = bool.fromEnvironment('VIEWS');

class _Vault implements DealKeyVault {
  _Vault(this.path);
  final String path;
  @override
  Future<String?> read() async => File(path).existsSync() ? File(path).readAsStringSync() : null;
  @override
  Future<void> write(String value) async => File(path).writeAsStringSync(value);
}

void main() {
  test('a link to two sealed files, made on $files', () async {
    expect(files, isNotEmpty);
    expect(out, isNotEmpty);
    final base = Uri.parse(files);
    final keyFile = File('$out.signer');
    final keys = keyFile.existsSync() ? NetKeys.fromScalar(NetCrypto.unhex(keyFile.readAsStringSync().trim())) : NetKeys.generate();
    keyFile.writeAsStringSync(NetCrypto.hex(keys.scalar));
    final me = KeysSigner(keys);
    final rooms = DealRooms(vault: _Vault('$out.keys'));
    if (readViews) {
      final links = await rooms.refresh(filesBase: base, signer: me);
      for (final l in links) {
        final views = await rooms.views(l, filesBase: base, signer: me);
        // ignore: avoid_print
        print('link ${l.id} ${l.gone ?? 'open'}: ${views.length} views');
        // ignore: avoid_print
        for (final v in views) print('  ${v.who} · ${v.file == null ? 'the link' : l.files[v.file!].name} · ${v.browser}');
      }
      return;
    }
    final seed = NetCrypto.hex(NetCrypto.randomBytes(32));
    final api = FilesApi(base: base, space: FileSeal.filesRoom(seed), token: FileSeal.filesToken(seed), signer: me);
    await api.ensure(owner: NetCrypto.hex(me.publicKey));

    Future<SpaceFile> add(String name, String mime, Uint8List plain) async {
      const chunk = 4096;
      final key = NetCrypto.randomBytes(32), prefix = NetCrypto.randomBytes(8);
      final id = await api.newBlob(FileSeal.sealedSize(plain.length, chunkSize: chunk));
      final sealed = FileSeal.sealRun(SealRun(key: key, prefix: prefix, fileId: id, size: plain.length, first: 0, plain: plain, chunkSize: chunk));
      await api.put(id, 0, sealed);
      await api.done(id);
      return SpaceFile(id: id, name: name, size: plain.length, mime: mime, sha: crypto.sha256.convert(plain).toString(), key: key, prefix: prefix, by: me.id, byName: 'Matt', at: DateTime.now().millisecondsSinceEpoch, chunk: chunk);
    }

    final memo = StringBuffer('Project Lantern: seed round memo\n\n');
    for (var i = 1; i <= 120; i++) {
      memo.writeln('$i. Uplink keeps text, voice, video and files sealed end to end on every device.');
    }
    final text = await add('Seed memo.txt', 'text/plain', Uint8List.fromList(utf8.encode(memo.toString())));
    final png = await add('Logo.png', 'image/png', File('site/icon.png').readAsBytesSync());
    final link = await rooms.make(filesBase: base, space: api.space, token: api.token, signer: me, life: DealLife.week, manifest: DealManifest(title: 'Project Lantern data room', from: 'Matt', files: [text, png], watermark: true, downloads: false));
    File(out).writeAsStringSync(link.url);
    // ignore: avoid_print
    print(link.url);
    expect(link.url, matches(RegExp(r'^https://satellite\.im/d/#[0-9a-f]{32}\.[A-Za-z0-9_-]{43}@127\.0\.0\.1:\d+$')));
  });
}
