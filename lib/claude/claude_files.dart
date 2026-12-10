/// The Claude chat's pictures and files (Matt, 2026-12-10: "Add the ability for the Claude plugin to view and send
/// images in chat for more robust prompting"): put up sealed and kept on the relay as a friend's are
/// (lib/friends/friend_files.dart), in the account's own space of files sent, and carried in the chat's message as a
/// card of where they are and their keys ([FileCard], ClaudeMessage.files), so each of the account's devices brings
/// them down: the phone that sent them, the computer that runs the task, and back.
library;

import 'dart:io' show File;

import '../files/files_store.dart';
import '../friends/file_card.dart';
import '../me/me.dart' show Me;
import '../platform_info.dart';
import '../sms.dart';
import '../voice/hangout.dart' show OutgoingFile;

class ClaudeFiles {
  ClaudeFiles._();

  /// Puts the files at [paths] up ([FileCard.mostFiles] at most): their card. Replaced in a test.
  static Future<Map<String, Object?>> Function(List<String> paths) put = _put;

  /// The file numbered [i] on [card] on this device, brought down where it is not yet: its path. Replaced in a test.
  static Future<String> Function(Map<String, Object?> card, int i) fetch = _fetch;

  /// The file numbered [i] on [card] where it is on this device already; null where not. Replaced in a test.
  static String? Function(Map<String, Object?> card, int i) cached = _cached;

  static Future<Map<String, Object?>> _put(List<String> paths) async {
    final mineKey = await Me.instance.mineKey();
    if (mineKey == null) throw StateError('pictures and files to Claude need an Uplink account on this device');
    final seed = FileCard.seedOf(mineKey);
    final channel = FileCard.channelOf(seed);
    final out = <OutgoingFile>[];
    for (final pick in paths.take(FileCard.mostFiles)) {
      if (pick.startsWith('content:')) {
        final kept = await Sms.instance.keepFile(pick);
        out.add(OutgoingFile(path: kept.path, name: kept.name, size: kept.size, mime: FileKind.mimeOf(kept.name), owned: true));
      } else {
        final cleaned = SpaceFile.cleanName(pick.split(PlatformInfo.pathSeparator).last.split('/').last);
        final name = cleaned.isEmpty ? 'File' : cleaned;
        out.add(OutgoingFile(path: pick, name: name, size: await File(pick).length(), mime: FileKind.mimeOf(name)));
      }
    }
    if (out.isEmpty) throw StateError('there was nothing to send');
    final files = <SpaceFile>[];
    for (final f in out) {
      files.add(await FilesStore.instance.uploadForChat(channel, f, byName: Me.instance.username ?? '', thumbMost: FileCard.thumbMost(out.length), moved: () {}));
    }
    return FileCard(seed: seed, files: files).toJson();
  }

  static ({FileCard card, SpaceFile file})? _of(Map<String, Object?> card, int i) {
    final c = FileCard.fromJson(card);
    if (c == null || i < 0 || i >= c.files.length) return null;
    return (card: c, file: c.files[i]);
  }

  static Future<String> _fetch(Map<String, Object?> card, int i) {
    final x = _of(card, i);
    if (x == null) throw StateError('there is no such file');
    return FilesStore.instance.fetch(FileCard.channelOf(x.card.seed), x.file);
  }

  static String? _cached(Map<String, Object?> card, int i) {
    final x = _of(card, i);
    if (x == null) return null;
    try {
      return FilesStore.instance.cached(x.file);
    } catch (_) {
      return null;
    }
  }
}
