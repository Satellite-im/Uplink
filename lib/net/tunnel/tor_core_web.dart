/// A browser has no Tor of the app's own: [TorCore.open] finds none.
library;

import 'tor_state.dart';

export 'tor_state.dart';

abstract class TorCore {
  static TorCore? open() => null;

  Future<int> start({String? into});
  TorState get state;
  int get progress;
  String get problem;
  void stop();
}
