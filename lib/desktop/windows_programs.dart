/// Windows' own programs by their whole paths. Asked for by name alone, Windows looks in the app's folder and in the
/// folder it was started from before its own, and would run what it finds there.
library;

import '../platform_info.dart';

/// Windows' folder, by its own word.
String get _windows => PlatformInfo.environment['SystemRoot'] ?? r'C:\Windows';

/// The program [name] ("explorer.exe") in Windows' folder.
String windowsProgram(String name) => '$_windows\\$name';

/// Windows' PowerShell, the one every Windows has.
String get windowsPowerShell => windowsProgram(r'System32\WindowsPowerShell\v1.0\powershell.exe');
