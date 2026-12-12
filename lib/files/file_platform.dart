import '../desktop/linux_dialogs.dart';
import 'dart:async';
import 'dart:io';
import '../platform_info.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../desktop/platform.dart' show MacPlatform;
import '../desktop/windows_programs.dart';
import 'browser_files.dart';
import '../sms.dart';
import '../l10n/words.dart';
import 'received_file.dart';

/// A file picked to go up: where it is on this device, and whether it is a copy the app made (a phone's), which goes
/// once it is up.
typedef PickedFile = ({String path, bool owned});

/// What a Files space asks of the device itself (Matt, 2026-11-17: "add full functionality for filesharing in a space"):
/// choosing files, saving one where the person says, sharing one to another app, opening one, files dropped on the
/// window, and files shared in from other apps.
///
/// - Android (android/.../MainActivity.kt): Android's own picker for any file, each copied into the app's folder
///   (`keepFile`) since the picker's permission ends with the app; "Save to" (`saveFile`); the share sheet
///   (`shareFile`); and files shared from other apps (`sharedFiles` and the `sharedFiles` event).
/// - Mac (macos/Runner/DeskChannels.swift, MainFlutterWindow.swift): the Open and Save panels for any file, the share
///   menu, and files dragged onto the window while a Files space is showing.
/// - Windows (windows/runner/clipboard.cpp): its Open dialog for any file or pictures, and a save into Downloads.
class FilePlatform {
  FilePlatform._();

  static const _system = MethodChannel('ghost_desktop/system');
  static const _drop = MethodChannel('ghost_desktop/drop');

  /// Whether this is a computer's app, or the Android phone's: never a browser, which has neither's channels.
  static bool get _desktop => !kIsWeb && (PlatformInfo.isMacOS || PlatformInfo.isWindows || PlatformInfo.isLinux);
  static bool get _phone => !kIsWeb && PlatformInfo.isAndroid;

  /// A page in a browser whose build has Files spaces (Sms.browserFiles): it picks, takes drops and saves through
  /// lib/files/browser_files.dart, with files that are no paths.
  static bool get _browser => kIsWeb && Sms.browserFiles;

  /// An iPhone or iPad of its own: pictures from Photos (ios/Runner/DeskChannels.swift `pickPictures`), each copied into
  /// the app's folder first, so they go once they are up, as a phone's do. No other kind of file yet.
  static bool get _photos => !kIsWeb && PlatformInfo.isIOS && Sms.standalone;

  /// Whether this device can choose files at all.
  static bool get canPick => _phone || _desktop || _browser;

  /// Whether this device can choose pictures to go with a message: wherever it can choose files, and an iPhone or iPad
  /// from Photos.
  static bool get canPickPictures => canPick || _photos;

  /// Whether files can be dragged onto the window here.
  static bool get canDrop => (!kIsWeb && PlatformInfo.isMacOS) || _browser;

  /// Whether a file can be opened in another app from here: not in a browser, where it would be opened in a tab of
  /// the app's own address (docs/OPEN_NETWORK.md, part 6).
  static bool get canOpen => !kIsWeb;

  /// Files chosen with the device's own picker, at most [most] where the picker can be told; none where it was put
  /// away. On an iPhone or iPad, pictures from Photos ([canPickPictures]).
  static Future<List<PickedFile>> pick({int most = 50}) async {
    if (_photos) return [for (final p in await MacPlatform.pickPictures(most: most)) (path: p, owned: true)];
    if (_phone) {
      final out = <PickedFile>[];
      for (final uri in await Sms.instance.pickFiles()) {
        out.add((path: (await Sms.instance.keepFile(uri)).path, owned: true));
      }
      return out;
    }
    return [for (final p in await pickPaths()) (path: p, owned: false)];
  }

  /// A computer's own panel for any file: the paths chosen. Also what a Telegram chat's + uses on a computer
  /// (lib/desktop/remote.dart).
  static Future<List<String>> pickPaths({int most = 50}) async {
    // Linux: the desktop's own chooser (lib/desktop/linux_dialogs.dart).
    if (!kIsWeb && PlatformInfo.isLinux) return linuxPick(most: most);
    try {
      return [for (final p in (await _system.invokeMethod<List>('pickFiles', {'most': most})) ?? const []) '$p'];
    } on MissingPluginException {
      // A desktop build without the any-file panel: its picture panel.
      return MacPlatform.pickPictures(most: most);
    } catch (_) {
      return const [];
    }
  }

  /// Copies a content address another app shared in to a file of the app's own: its path.
  static Future<String?> keep(String uri) async {
    try {
      return (await Sms.instance.keepFile(uri)).path;
    } catch (_) {
      return null;
    }
  }

  /// Whether a file can be saved out of the app here (an iPhone's Files export is not built yet).
  static bool get canSave => _phone || _desktop || _browser;

  /// Saves the file at [path] where the person says, under [name]: where it went in words, or null where it was not
  /// saved.
  static Future<String?> save(String path, String name, String mime) async {
    if (!canSave) return null;
    // A browser: what came down is held in the tab under [path], and saved to the browser's downloads from there.
    if (_browser) {
      BrowserFiles.save(path, name);
      return 'Saved to your downloads';
    }
    if (_phone) return await Sms.instance.saveFile(path, name, mime) ? 'Saved' : null;
    if (!kIsWeb && PlatformInfo.isMacOS) {
      final to = await _system.invokeMethod<String>('saveFile', {'name': name});
      if (to == null) return null;
      await File(path).copy(to);
      return 'Saved to ${to.split('/').reversed.skip(1).firstOrNull ?? 'your Mac'}';
    }
    // Elsewhere: into Downloads, under a name not already taken.
    final home = PlatformInfo.environment['USERPROFILE'] ?? PlatformInfo.environment['HOME'] ?? Directory.systemTemp.path;
    final dir = Directory('$home${PlatformInfo.pathSeparator}Downloads')..createSync(recursive: true);
    var target = File('${dir.path}${PlatformInfo.pathSeparator}$name');
    final dot = name.lastIndexOf('.');
    for (var n = 2; target.existsSync(); n++) {
      target = File('${dir.path}${PlatformInfo.pathSeparator}${dot > 0 ? '${name.substring(0, dot)} ($n)${name.substring(dot)}' : '$name ($n)'}');
    }
    await File(path).copy(target.path);
    // A received file's mark goes with it: a copy made in Downloads is as much from the internet as it was.
    if (PlatformInfo.isWindows && await File(zoneOf(path)).exists()) await markFromInternet(target.path);
    return 'Saved to Downloads';
  }

  /// Whether a picture can be put on the clipboard here, to paste into another app (GMFB-92): Android and a Mac.
  /// Windows and Linux have no way in yet.
  static bool get canCopyPicture => _phone || (!kIsWeb && PlatformInfo.isMacOS);

  /// Puts the picture at [path] on the clipboard: whether it went.
  static Future<bool> copyPicture(String path, String name) async {
    try {
      if (_phone) return await Sms.instance.copyPicture(path, name);
      if (!kIsWeb && PlatformInfo.isMacOS) return await _system.invokeMethod<bool>('copyImage', {'path': path}) ?? false;
    } catch (_) {}
    return false;
  }

  /// Whether this device can share a file to another app.
  static bool get canShare => _phone || (!kIsWeb && PlatformInfo.isMacOS);

  /// Hands the file at [path] to the system to share with another app: on Android and a Mac, nothing elsewhere.
  static Future<void> share(String path, String name, String mime) async {
    if (_phone) return Sms.instance.shareFile(path, name, mime);
    if (!kIsWeb && PlatformInfo.isMacOS) await _system.invokeMethod('shareFile', {'path': path});
  }

  /// Whether a file named [name] runs something when opened ([programEnding]): offered as Show in its folder, never Open.
  static bool runsCode(String name) => programEnding(name) != null;

  /// Opens the file at [path] in whichever app reads its kind, and says whether it was handed over: never one that runs
  /// something, by the name it is shown under, by its real one ([programEndingOf]) or by
  /// its first bytes ([programInside]), nor anything that is no file of
  /// this device's (a folder, an address).
  static Future<bool> open(String path, String name) async {
    if (!canOpen || programEndingOf(path, name) != null || programInside(path)) return false;
    if (_phone) {
      await Sms.instance.openFile(path, name: name);
      return true;
    }
    if (FileSystemEntity.typeSync(path) != FileSystemEntityType.file) return false;
    final (opener, args) = opening(path, windows: PlatformInfo.isWindows, linux: PlatformInfo.isLinux);
    await run(opener, args);
    return true;
  }

  /// What a computer opens the file at [path] with.
  @visibleForTesting
  static (String, List<String>) opening(String path, {bool windows = false, bool linux = false}) => 
      // Windows' explorer takes a / for one of its own switches: a path with one opened the Documents folder instead.
      windows ? _explorer(path.replaceAll('/', r'\')) : (linux ? 'xdg-open' : 'open', [path]);

  /// Windows' explorer, given [path]: to open it, or to show it in its folder.
  ///
  /// It reads its command line itself and takes a comma for the end of a path, unless the path is in quotes, and Dart
  /// puts quotes only where there is a space. So a path with a comma and no space is given by PowerShell, which passes
  /// on what it is told as it is. No path on Windows has a `"` in it; a `'`, and the curly ones PowerShell reads as one,
  /// are doubled.
  static (String, List<String>) _explorer(String path, {bool select = false}) {
    if (!path.contains(',') || path.contains(' ')) return (windowsProgram('explorer.exe'), [if (select) '/select,', path]);
    final said = path.replaceAllMapped(RegExp("['\u2018\u2019\u201a\u201b]"), (m) => '${m[0]}${m[0]}');
    return (windowsPowerShell, ['-NoProfile', '-NonInteractive', '-Command', "Start-Process '${windowsProgram('explorer.exe')}' -ArgumentList '${select ? '/select,' : ''}\"$said\"'"]);
  }

  /// Starts a program of the system's and waits for it. Replaced in a test.
  @visibleForTesting
  static Future<int> Function(String program, List<String> args) run = started;

  @visibleForTesting
  static Future<int> started(String program, List<String> args) async {
    try {
      return (await Process.run(program, args)).exitCode;
    } on ProcessException {
      return -1;
    }
  }

  /// Whether a file can be shown in its folder: a computer's app.
  static bool get canReveal => _desktop;

  /// What showing a file in its folder is called here.
  static String get revealWord => PlatformInfo.isMacOS ? 'Show in Finder'.t : 'Show in folder'.t;

  /// Shows the file at [path] in its folder, selected there; it is not opened.
  static Future<void> reveal(String path) async {
    if (!_desktop) return;
    for (final (program, args) in revealing(path, windows: PlatformInfo.isWindows, linux: PlatformInfo.isLinux)) {
      final said = await run(program, args);
      // Windows' explorer answers 1 though it did as it was asked.
      if (said == 0 || PlatformInfo.isWindows) return;
    }
  }

  /// What shows the file at [path] in its folder, each to be tried where the one before could not. On Linux the file
  /// manager is asked to select it, as browsers ask; one that can't is given the folder alone.
  @visibleForTesting
  static List<(String, List<String>)> revealing(String path, {bool windows = false, bool linux = false}) {
    if (windows) return [_explorer(path.replaceAll('/', r'\'), select: true)];
    if (!linux) return [('open', ['-R', path])];
    // A comma would end the one address in dbus-send's list of them.
    final address = Uri.file(path, windows: false).toString().replaceAll(',', '%2C');
    return [
      ('dbus-send', ['--session', '--print-reply', '--dest=org.freedesktop.FileManager1', '--type=method_call', '/org/freedesktop/FileManager1', 'org.freedesktop.FileManager1.ShowItems', 'array:string:$address', 'string:']),
      ('xdg-open', [path.substring(0, path.lastIndexOf('/') + 1)]),
    ];
  }

  // --- files dropped on the window -----------------------------------------------------------------------------------

  /// True while files are dragged over the window, with a Files space showing.
  static final ValueNotifier<bool> over = ValueNotifier(false);
  static final _dropped = StreamController<List<String>>.broadcast();
  static int _targets = 0;
  static bool _listening = false;

  /// The paths of files dropped on the window while a Files space is showing.
  static Stream<List<String>> get dropped => _dropped.stream;

  /// A Files space on the screen says it takes drops ([on]), and stops when it goes.
  static void dropTarget(bool on) {
    if (!canDrop) return;
    if (!_listening) {
      _listening = true;
      _drop.setMethodCallHandler((call) async {
        final args = (call.arguments as Map?) ?? const {};
        if (call.method == 'over') over.value = args['on'] == true;
        if (call.method == 'dropped') _dropped.add([for (final p in (args['paths'] as List? ?? const [])) '$p']);
        return null;
      });
    }
    _targets = (_targets + (on ? 1 : -1)).clamp(0, 1 << 20);
    unawaited(_drop.invokeMethod('target', {'on': _targets > 0}).catchError((_) => null));
  }

  // --- files shared in from other apps (Android) ---------------------------------------------------------------------

  /// Files another app shared in: their content addresses, as they come and (once, at start) any that came before.
  static Stream<List<String>> sharedIn() async* {
    if (!_phone) return;
    try {
      final before = await Sms.instance.sharedFiles();
      if (before.isNotEmpty) yield before;
    } catch (_) {}
    yield* Sms.instance.sharedIn.stream;
  }
}
