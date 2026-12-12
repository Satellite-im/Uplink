/// What a file somebody sent may do on this device (Matt, 2026-12-12: "Fix now, release 0.13.63"): whether opening it
/// would run something ([programEnding]), and the mark that says it came from the internet ([markFromInternet]). Used
/// by everything that opens or brings down a received file: a Files space, a circle's chat, a network's, a text's.
library;

import 'dart:io';

import '../platform_info.dart';

/// Endings that run something when opened, or change how the computer is set up, rather than show something. A file
/// with one of these is never opened from here, whoever sent it: it can be shown in its folder, or saved.
const _runs = {
  // macOS: programs, scripts, things that are put into the system, disk images, and links that open other things.
  'app', 'appex', 'bundle', 'command', 'terminal', 'tool', 'workflow', 'wflow', 'action', 'caction', 'shortcut', 'scpt', 'scptd', 'applescript', 'osascript', 'osax',
  'pkg', 'mpkg', 'dist', 'kext', 'dext', 'systemextension', 'prefpane', 'plugin', 'qlgenerator', 'mdimporter', 'saver', 'service', 'component', 'xpc', 'safariextz', 'wdgt',
  'mobileconfig', 'configprofile', 'provisionprofile', 'dmg', 'sparseimage', 'sparsebundle', 'smi', 'dc42', 'udif', 'ndif', 'cdr', 'toast', 'xip',
  'webloc', 'fileloc', 'inetloc', 'ftploc', 'afploc', 'vncloc', 'nwloc', 'networkconnect',
  // Windows: programs and what is loaded into them.
  'exe', 'com', 'pif', 'scr', 'cpl', 'dll', 'ocx', 'drv', 'sys', 'efi', 'fon', 'msi', 'msp', 'mst', 'msu', 'msix', 'msixbundle', 'appx', 'appxbundle', 'appinstaller', 'application', 'appref-ms', 'gadget', 'vsix', 'xbap',
  // Windows: scripts, and what its own tools act on.
  'bat', 'cmd', 'js', 'jse', 'mjs', 'cjs', 'vb', 'vbe', 'vbs', 'vbscript', 'ws', 'wsc', 'wsf', 'wsh', 'wsb', 'sct', 'shb', 'shs', 'hta', 'chm', 'hlp', 'its', 'job', 'msc', 'reg', 'inf', 'ins', 'isp', 'rdp',
  'ps1', 'ps1xml', 'ps2', 'ps2xml', 'psc1', 'psc2', 'psd1', 'psm1', 'psdm1', 'pssc', 'cdxml', 'msh', 'msh1', 'msh2', 'mshxml', 'msh1xml', 'msh2xml', 'ahk', 'au3', 'a3x',
  'diagcab', 'diagcfg', 'diagpkg', 'perfmoncfg', 'msrcincident', 'xrm-ms', 'grp', 'prf', 'theme', 'themepack', 'deskthemepack', 'cab',
  // Windows: links and searches that open something elsewhere.
  'lnk', 'url', 'website', 'scf', 'xnk', 'library-ms', 'search-ms', 'searchconnector-ms', 'settingcontent-ms', 'desklink', 'mapimail', 'mydocs', 'zfsendtotarget', 'osdx',
  // Windows: what Office loads as code, or runs as a database's own.
  'xll', 'xla', 'xlam', 'wll', 'ppa', 'ppam', 'iqy', 'slk', 'ade', 'adp', 'accde', 'accdr', 'mda', 'mdb', 'mde', 'udl',
  // Office files that carry macros, which are programs.
  'docm', 'dotm', 'xlsm', 'xltm', 'pptm', 'potm', 'ppsm', 'sldm',
  // Disks, which Windows and a Mac put in place as they are opened.
  'iso', 'img', 'vhd', 'vhdx',
  // Linux: programs, packages, and what starts one.
  'run', 'bin', 'out', 'elf', 'so', 'ko', 'x86', 'x86_64', 'appimage', 'deb', 'rpm', 'udeb', 'snap', 'flatpak', 'flatpakref', 'flatpakrepo', 'desktop', 'kdelnk', 'autorun', 'timer', 'plasmoid', 'shar',
  // Scripts and Java, anywhere.
  'sh', 'bash', 'zsh', 'csh', 'tcsh', 'ksh', 'dash', 'fish', 'py', 'pyc', 'pyo', 'pyw', 'pyz', 'pyzw', 'pl', 'rb', 'rbw', 'tcl', 'lua', 'jar', 'jnlp', 'class',
  // Android
  'apk', 'xapk', 'apks', 'apkm', 'aab',
};

/// Office's old kinds, whose ending is also how one with macros begins (`doc`, `docm`): shortened or not, opened.
const _office = {'doc', 'dot', 'xls', 'xlt', 'ppt', 'pot', 'pps'};

/// What Windows drops from the end of a name (dots and spaces), and what is not seen there (marks that are drawn as
/// nothing): "setup.exe. " is kept, and runs, as "setup.exe".
final _tail = RegExp(r'[.\u0000-\u0020\u007f-\u00a0\u00ad\u061c\u180e\u2000-\u200f\u2028-\u202f\u205f-\u206f\u3000\ufe00-\ufe0f\ufeff]+$');

/// Marks drawn as nothing, taken out of an ending wherever they stand in it.
final _unseen = RegExp(r'[\u0000-\u0020\u007f-\u00a0\u00ad\u061c\u180e\u200b-\u200f\u2028-\u202e\u2060-\u206f\ufe00-\ufe0f\ufeff]');

/// The ending of [name] by which opening it would run something ("exe"), or null where it is one that is shown. Only
/// the last part of a path counts, and these are read as the system reads them, not as they look:
///
/// - trailing dots, spaces and unseen marks, which Windows drops (`setup.exe.`);
/// - a `:`, after which Windows names a stream of the file before it (`setup.exe:notes.txt`), and a `,`, where its
///   `explorer` may stop reading (`setup.exe,notes.txt`): each part's own ending counts;
/// - an ending that names a Windows shell class (`notes.{3050f4d8-…}`), which opens as that class does;
/// - a name shortened to 8.3 (`SETTIN~1.SET`): its ending is the first three letters of the real one.
String? programEnding(String name) {
  final last = name.split(RegExp(r'[/\\]')).last;
  for (final part in last.split(RegExp(r'[:,]'))) {
    final whole = part.replaceFirst(_tail, '');
    final dot = whole.lastIndexOf('.');
    if (dot < 0) continue;
    final ending = whole.substring(dot + 1).replaceAll(_unseen, '').toLowerCase();
    if (_runs.contains(ending)) return ending;
    if (ending.startsWith('{')) return ending;
    if (ending.length == 3 && RegExp(r'~\d+$').hasMatch(whole.substring(0, dot)) && !_office.contains(ending) && _runs.any((r) => r.length > 3 && r.startsWith(ending))) return ending;
  }
  return null;
}

/// The ending by which opening the file at [path], shown as [name], would run something; null where neither its shown
/// name, nor its real one, nor the one a link or a shortened name stands for, is such a file's. The system goes by the
/// real one; a person goes by the shown one.
String? programEndingOf(String path, [String? name]) {
  final told = (name == null ? null : programEnding(name)) ?? programEnding(path);
  if (told != null) return told;
  try {
    return programEnding(File(path).resolveSymbolicLinksSync());
  } catch (_) {
    return null;
  }
}

/// The ending a file sent as [name] is kept under here (".pdf"), or none where it isn't one to ten plain letters and
/// digits: the sender writes the name, and what follows its last dot went into the file's own path as it came
/// ("exe ", which Windows keeps as "exe").
String keptEnding(String name) => RegExp(r'\.[A-Za-z0-9]{1,10}$').stringMatch(name) ?? '';

/// Told of every file marked; a test's.
void Function(String path)? markedForTest;

/// Marks the file at [path] as downloaded from the internet: the quarantine attribute on a Mac, the Zone.Identifier
/// stream (zone 3, the internet) on Windows. So the system's own checks (Gatekeeper, SmartScreen, Office's Protected
/// View) still look at it, as they do at a browser's download. Nothing elsewhere; a failure is no matter (the file is
/// still there).
Future<void> markFromInternet(String path) async {
  markedForTest?.call(path);
  try {
    if (PlatformInfo.isMacOS) {
      final secs = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toRadixString(16);
      await Process.run('xattr', ['-w', 'com.apple.quarantine', '0081;$secs;Uplink;', path]);
    } else if (PlatformInfo.isWindows) {
      await File(zoneOf(path)).writeAsString('[ZoneTransfer]\r\nZoneId=3\r\n');
    }
  } catch (_) {}
}

/// The stream Windows keeps that mark in, beside the file's own.
String zoneOf(String path) => '$path:Zone.Identifier';

/// Endings that are only ever drawn or played here.
const _drawn = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'heif', 'bmp', 'mp4', 'm4v', 'mov', 'webm', 'mkv', '3gp', 'ogg', 'oga', 'opus', 'mp3', 'm4a', 'aac', 'wav'};

bool _isDrawn(String path) => _drawn.contains(path.split('.').last.toLowerCase());

/// A network's file just brought down to [path]: marked before it is told of, so it can't be opened first. A picture, a
/// video or a sound is drawn or played here, and doesn't wait for its mark.
Future<void> markFetchedFile(String path) async {
  final mark = markFromInternet(path);
  if (!_isDrawn(path)) await mark;
}

/// A network's file at [path], found here from an earlier run of the app: marked too, since one brought down before
/// 0.13.63 never was. Not a picture, a video or a sound, of which a chat finds hundreds, each a program started on a
/// Mac to say it.
Future<void> markFoundFile(String path) async {
  if (!_isDrawn(path)) await markFromInternet(path);
}
