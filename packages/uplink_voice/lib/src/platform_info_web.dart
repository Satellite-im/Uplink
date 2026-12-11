/// In a browser (platform_info.dart), where `dart:io`'s `Platform` throws whatever it is asked: the same questions,
/// answered without it.
abstract final class PlatformInfo {
  static const bool isWeb = true;

  // A browser is none of the five, whatever it runs on.
  static bool get isAndroid => false;
  static bool get isIOS => false;
  static bool get isMacOS => false;
  static bool get isWindows => false;
  static bool get isLinux => false;
  static String get pathSeparator => '/';
  static Map<String, String> get environment => const <String, String>{};
}
