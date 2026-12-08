/// A browser has no VPN of the app's own: [CoreVpn.open] finds none.
library;

abstract class CoreVpn {
  static CoreVpn? open() => null;

  int start(String config, String user);
  int get state;
  ({int rx, int tx})? get stats;
  String get problem;
  void stop();
}
