import 'dart:io';

import '../platform_info.dart';

/// A secret written where only this account on the computer can read it: an identity's key, an account's words or
/// password key, the app lock's record, wherever the Keychain doesn't hold them (Windows, Linux, a build signed for one
/// Mac alone). The Stage 1 security baseline, 2026-12-01: "some Linux/desktop identity and account-secret paths do not
/// explicitly enforce 0700 directories and 0600 files". The app's folder is closed to other accounts as the app opens
/// (DeskStore.closeFolder); this closes each secret's file as well, so a copy of the folder, or one restored from a
/// backup, keeps it closed too.
///
/// Windows keeps the person's AppData to them already, and an iPhone its app's container: there it is written plainly.
class PrivateFiles {
  static bool get _closable => !PlatformInfo.isWindows && !PlatformInfo.isIOS;

  /// [text] written to [file] so that only this account can read it: into `<file>.new`, made `0600` before anything is
  /// in it, then moved into place, so the secret never lies anywhere another account could read, and a write cut short
  /// leaves the old one whole.
  static void writeSync(File file, String text) {
    if (!_closable) {
      file.writeAsStringSync(text, flush: true);
      return;
    }
    final temp = File('${file.path}.new');
    temp.writeAsStringSync('', flush: true);
    try {
      Process.runSync('/bin/chmod', ['600', temp.path]);
    } catch (_) {}
    temp.writeAsStringSync(text, flush: true);
    temp.renameSync(file.path);
  }
}
