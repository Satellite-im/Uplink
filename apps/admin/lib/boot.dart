import 'dart:async';

import 'package:ghost_messaging/account/account.dart' show Account;
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/friends/friend_devices.dart' show FriendDevices;
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/net/auto_relay.dart' show AutoRelay;
import 'package:ghost_messaging/net/circle_fallback.dart' show CircleFallback;
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/voice/channels.dart' show Voice;

/// What Uplink Admin starts once the account's store is read: the relay, the account's spaces and its circles, the
/// profile and the account, and nothing else. Not friends or direct messages, the Claude chat, notes, scheduled
/// messages or files: those are Uplink's, and a second device answering them would answer twice. In Uplink the
/// same steps are lib/people.dart startPeople's, in the same order.
void startAdmin(AppState app) {
  // A friend's device said in their conversation is how the routes know an account's devices: the store, empty.
  FriendDevices.instance ??= FriendDevices(AppMeStore(app));
  unawaited(Net.instance.start(app).then((_) => Voice.instance.start(app)).then((_) => Circles.instance.start(app)).catchError((Object _) {}));
  // The fastest of Uplink's relays where none was chosen, and a circle's own where Uplink's are down.
  AutoRelay.instance.start(app, busy: () => false);
  CircleFallback.instance.start(app, busy: () => false);
  Me.instance.start(AppMeStore(app), Net.instance, () => Net.instance.hub, needHub: (yes) => Net.instance.want('me', yes));
  Account.instance.start(AppMeStore(app));
}
