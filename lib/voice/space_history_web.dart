/// In a browser (space_history.dart): no files; a space's messages stay in the app's choices.
class SpaceHistory {
  SpaceHistory._();
  static final instance = SpaceHistory._();

  /// Whether a space's messages go to files here: never in a browser.
  bool get on => false;

  Future<void> ready() async {}

  String? read(String room) => null;

  void write(String room, String json) {}

  void writeLater(String room, String Function() make) {}

  Future<void> flush() async {}
}
