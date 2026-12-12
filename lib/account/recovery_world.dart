/// What a start over with new keys tells and copies on this install (lib/account/recovery.dart; docs/COMPROMISE_RECOVERY.md,
/// sections 5 to 8): friends, circles, paired computers and My files.
library;

import '../circles/circles.dart';
import '../files/drive.dart';
import '../files/files_store.dart';
import '../friends/buddies.dart';
import '../net/hub_carrier.dart' show NetSigner;
import '../net/move_statement.dart';
import '../net/net.dart';
import '../platform_info.dart';
import '../sms.dart';
import '../voice/voice.dart' show VoiceChannel;
import 'account.dart';

/// The app's own: Buddies, Circles, the phone's paired computers, and FilesStore.
class AppRecoveryWorld implements RecoveryWorld {
  AppRecoveryWorld({DriveFiles? files}) : _files = files;
  final DriveFiles? _files;

  @override
  Future<bool> ready() async => Buddies.instance.started && Circles.instance.signer != null;

  @override
  Future<void> wipeIdentityKeys() async {
    try {
      await Net.instance.board?.fs?.wipe();
      await Net.instance.board?.seen?.wipe();
    } catch (_) {}
    try {
      await Circles.instance.keys?.wipe();
    } catch (_) {}
  }

  @override
  Future<({int told, int of})> tellFriends(MoveStatement mv, Set<String> done) => Buddies.instance.tellMoved(mv, done);

  @override
  Future<({int told, int of})> tellCircles(NetSigner old, MoveStatement mv, Set<String> done) => Circles.instance.sayMoved(old, mv, done);

  @override
  Future<bool> forgetComputers() async {
    // A phone's pairings (the Android side keeps them): a copied computer's pairing key would be handed the new identity
    // at its next handover (section 7). Elsewhere there are none to forget here.
    if (!PlatformInfo.isAndroid || Sms.standalone) return true;
    try {
      for (final c in await Sms.instance.computers()) {
        await Sms.instance.unpairComputer(c.id);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> copyDrive(List<int> oldMine, List<int> newMine, Map<String, Object?> kept) =>
      DriveMove(_files ?? StoreDriveFiles()).turn(Drive.channelOf(oldMine), Drive.channelOf(newMine), kept);
}

/// One file of a drive, as copying it needs.
typedef DriveFile = ({String id, String name, String? folder, int size});

/// A drive's files, as [DriveMove] reads and writes them: FilesStore's ([StoreDriveFiles]), or a test's.
abstract class DriveFiles {
  /// [c]'s files and folders as the relay has them now; null where it couldn't be read.
  Future<({List<DriveFile> files, Set<String> folders})?> read(VoiceChannel c);
  Future<bool> newFolder(VoiceChannel c, String path);

  /// [id] of [c] brought down to this device: its path; null where it couldn't be.
  Future<String?> fetch(VoiceChannel c, String id);

  /// The file at [path] put in the upload queue for [c]'s [folder] (kept across restarts).
  void upload(VoiceChannel c, String path, String? folder);
  Future<bool> delete(VoiceChannel c, String id);
}

/// Copying My files to the new words' drive (section 8): every folder made there, every file brought down and put in
/// the upload queue (resumable, as any upload is), and each file removed from the old drive once the new one lists a
/// file of its name, size and folder. A turn does what it can and says whether the old drive is empty.
class DriveMove {
  DriveMove(this.files);
  final DriveFiles files;

  /// [kept]: `q` the old files put in the queue, `gone` those removed from the old drive, `of` how many there were,
  /// `copied` how many are on the new drive, `done` once the old drive is empty.
  Future<bool> turn(VoiceChannel from, VoiceChannel to, Map<String, Object?> kept) async {
    final had = await files.read(from);
    final have = await files.read(to);
    if (had == null || have == null) return false;
    final queued = {...(kept['q'] as List? ?? const []).cast<String>()};
    final gone = {...(kept['gone'] as List? ?? const []).cast<String>()};
    kept['of'] = had.files.length + gone.length;
    // Folders first, the shallow ones before what is inside them.
    for (final f in [...had.folders]..sort((a, b) => '/'.allMatches(a).length.compareTo('/'.allMatches(b).length))) {
      if (!have.folders.contains(f)) await files.newFolder(to, f);
    }
    String place(String name, String? folder, int size) => '${folder ?? ''}\u0000$name\u0000$size';
    final there = {for (final f in have.files) place(f.name, f.folder, f.size)};
    for (final f in had.files) {
      if (there.contains(place(f.name, f.folder, f.size))) {
        if (await files.delete(from, f.id)) gone.add(f.id);
      } else if (!queued.contains(f.id)) {
        final path = await files.fetch(from, f.id);
        if (path == null) continue;
        files.upload(to, path, f.folder);
        queued.add(f.id);
      }
    }
    kept['q'] = [...queued];
    kept['gone'] = [...gone];
    kept['copied'] = gone.length;
    final empty = had.files.every((f) => gone.contains(f.id));
    if (empty) kept['done'] = true;
    return empty;
  }
}

/// [DriveFiles] through the app's FilesStore.
class StoreDriveFiles implements DriveFiles {
  StoreDriveFiles([FilesStore? store]) : _store = store;
  final FilesStore? _store;
  FilesStore get store => _store ?? FilesStore.instance;

  @override
  Future<({List<DriveFile> files, Set<String> folders})?> read(VoiceChannel c) async {
    final s = store.of(c);
    await s.refresh();
    if (s.error != null || !s.ready) return null;
    return (files: [for (final f in s.files.values) (id: f.id, name: f.name, folder: f.folder, size: f.size)], folders: s.folders);
  }

  @override
  Future<bool> newFolder(VoiceChannel c, String path) {
    final i = path.lastIndexOf('/');
    return store.newFolder(c, i < 0 ? path : path.substring(i + 1), parent: i < 0 ? null : path.substring(0, i));
  }

  @override
  Future<String?> fetch(VoiceChannel c, String id) async {
    final f = store.of(c).files[id];
    if (f == null) return null;
    try {
      return await store.fetch(c, f);
    } catch (_) {
      return null;
    }
  }

  @override
  void upload(VoiceChannel c, String path, String? folder) => store.upload(c, [path], folder: folder, synced: true);

  @override
  Future<bool> delete(VoiceChannel c, String id) async {
    final f = store.of(c).files[id];
    return f == null ? true : store.delete(c, f);
  }
}
