/// Claude as a member of its own (Matt, 2026-12-01, of Claude in circles: "the claude plugin is not talking as it's own
/// user it's talking as me").
///
/// Until this, the device answering for a circle wrote Claude's answers into the chat itself, as its own install, marked
/// with a note that each member's app drew as Claude's: on the answering device they were its owner's own messages
/// (their name, on their side of the chat), and the relay, a build from before and every list of who wrote what saw
/// them as theirs. Now Claude has an identity of its own: a key pair made on the answering device and kept in its
/// keychain, whose id the circle's manifest names (`ci`, beside `h`, the install that answers). That device connects to
/// the relay a second time as Claude, joins a space's chat as Claude where it answers (and stays there, so Claude is
/// among those present), and Claude's answers are Claude's: written from Claude's id, under Claude's name, in every
/// member's app and on the relay. A member's app draws a message as Claude's where it is from the id the manifest names.
///
/// Where that connection can't be made in time (the relay slow, or refusing a second connection), the answer goes as
/// it did before, from the answering install with Claude's note, so a question is never left unanswered.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../net/crypto.dart';
import '../net/forward_secrecy.dart' show FsStore;
import '../net/hub_carrier.dart';
import '../net/net.dart';
import '../voice/hangout.dart';
import '../voice/voice.dart';
import 'claude.dart';

/// Where Claude's answer is written: a room in which Claude is the one writing. Replaced by a test.
abstract class ClaudeSpeaker {
  /// Claude's id on the relay.
  Future<String> id();

  /// [channel]'s chat as Claude: joined, ready to be written in; null where it couldn't be in time.
  Future<HangoutRoom?> roomFor(VoiceChannel channel);
}

/// Claude's own identity and its connection to the relay, on the device that answers.
class ClaudeVoice implements ClaudeSpeaker {
  ClaudeVoice({required this.secrets, HubCarrier Function(NetSigner signer)? hubFor}) : _hubFor = hubFor ?? _appHub;

  final FsStore secrets;
  final HubCarrier Function(NetSigner signer) _hubFor;

  static const _keyName = 'claude_identity';

  /// How long a space's chat may take to be joined before the answer goes the old way.
  static const joinWithin = Duration(seconds: 15);

  NetKeys? _keys;
  HubCarrier? _hub;
  final Map<String, HangoutRoom> _rooms = {};

  Future<NetKeys> keys() async {
    final had = _keys;
    if (had != null) return had;
    String? kept;
    try {
      kept = await secrets.read(_keyName);
    } catch (_) {}
    if (kept != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(kept)) return _keys = NetKeys.fromScalar(NetCrypto.unhex(kept));
    final made = NetKeys.generate();
    try {
      await secrets.write(_keyName, NetCrypto.hex(made.scalar));
    } catch (_) {}
    return _keys = made;
  }

  @override
  Future<String> id() async => (await keys()).id;

  @override
  Future<HangoutRoom?> roomFor(VoiceChannel channel) async {
    final k = await keys();
    final signer = KeysSigner(k);
    final hub = _hub ??= _hubFor(signer);
    unawaited(hub.start());
    final room = _rooms[channel.seed] ??= HangoutRoom(channel: channel, route: HubVoiceRoute(hub), name: claudeName, signer: signer, store: MemoryHangoutStore(), bare: true);
    // Held since an earlier answer: the space may have been opened to websites or closed since, which says what its words
    // are sealed with.
    if (room.channel != channel || room.channel.web != channel.web) room.updateChannel(channel);
    if (!room.reached) {
      unawaited(room.open());
      final until = DateTime.now().add(joinWithin);
      while (!room.reached && DateTime.now().isBefore(until)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    return room.reached ? room : null;
  }

  /// The app's relay, as the app reaches it, with its pass phrase where it has one.
  static HubCarrier _appHub(NetSigner signer) {
    final app = Net.instance.hub;
    final hub = HubCarrier(url: app?.url ?? Net.instance.hubUrl, signer: signer);
    hub.pass = app?.pass;
    return hub;
  }

  /// Leaves every room and the relay.
  Future<void> stop() async {
    for (final r in _rooms.values) {
      await r.close();
    }
    _rooms.clear();
    await _hub?.stop();
    _hub = null;
  }

  @visibleForTesting
  int get rooms => _rooms.length;
}

/// Claude's identity for a test: an id of its own, and no connection, so answers go the old way.
@visibleForTesting
class ClaudeQuietSpeaker implements ClaudeSpeaker {
  ClaudeQuietSpeaker([String? id]) : _id = id ?? NetKeys.generate().id;
  final String _id;
  @override
  Future<String> id() async => _id;
  @override
  Future<HangoutRoom?> roomFor(VoiceChannel channel) async => null;
}
