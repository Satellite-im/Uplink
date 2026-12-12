import 'package:flutter/foundation.dart';

import 'sms.dart' show Person;

/// A message that just came, as the island at the sidebar's foot says it (lib/ui/profile_island.dart): the
/// conversation it is in, who wrote, and their newest line as a notification would say it ("New message" where
/// previews are off or the app's lock is over it). [people] is whoever is in the conversation, where whoever told of
/// it knew (a text from the phone), for their face: the island reads them itself where it is null.
@immutable
class IslandNotice {
  const IslandNotice({required this.thread, required this.who, required this.said, this.people});
  final int thread;
  final String who;
  final String said;
  final List<Person>? people;
}

/// The newest message a computer's notifications were told of (lib/desktop/notices.dart), for the island to say while
/// the app is in front, where the computer's own notification is not shown. Never one for a conversation that is muted
/// or already read: its callers see to that.
class IslandNotices {
  IslandNotices._();

  /// The newest; null until one comes. Each is a new thing to say, the same words twice included.
  static final latest = ValueNotifier<IslandNotice?>(null);

  static void say(int thread, String who, String said, {List<Person>? people}) => latest.value = IslandNotice(thread: thread, who: who, said: said, people: people);
}
