import 'dart:io';

import 'sdk_spaces.dart';

/// The SDK spaces in a file of Uplink Admin's folder that only this computer's person may read (mode 600 where there
/// are modes), written whole each time through a file beside it.
class FileSdkKeep implements SdkKeep {
  FileSdkKeep(this.file);
  final File file;

  @override
  Future<String?> read() async => await file.exists() ? file.readAsString() : null;

  @override
  Future<void> write(String json) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    if (!Platform.isWindows) await Process.run('chmod', ['600', tmp.path]);
    await tmp.rename(file.path);
  }
}
