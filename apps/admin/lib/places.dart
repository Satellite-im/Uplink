import 'dart:io';

/// Where Uplink Admin keeps everything: a folder of its own, never Uplink's, so the two are two devices of an account
/// and neither reads or deletes the other's. `UPLINK_ADMIN_DIR` names another (a second copy, a test).
Directory adminFolder([Map<String, String>? environment]) {
  final env = environment ?? Platform.environment;
  final given = env['UPLINK_ADMIN_DIR'];
  if (given != null && given.isNotEmpty) return Directory(given);
  if (Platform.isWindows) return Directory('${env['APPDATA'] ?? env['LOCALAPPDATA'] ?? Directory.systemTemp.path}\\Uplink Admin');
  final home = env['HOME'] ?? Directory.systemTemp.path;
  if (Platform.isMacOS) return Directory('$home/Library/Application Support/Uplink Admin');
  return Directory('${env['XDG_DATA_HOME'] ?? '$home/.local/share'}/uplink-admin');
}
