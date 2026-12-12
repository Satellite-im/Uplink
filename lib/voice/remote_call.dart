/// A call on one of your devices, worked from another (GMFB-67, Kevin: "If one device is in a call, it would be really
/// convenient to use other devices to control things like mute and deafen and call volume. For example if I were
/// chatting from my pc a large control panel on my phone with a big mute button could be nice. Just don't forget a
/// switch to this device button would be important.").
///
/// Said between this account's own devices in sealed `voice` envelopes through the hub, as a friend's call answered on
/// one device is (lib/voice/friend_calls.dart, `answered`), each naming the device it is from (`d`):
///
/// - **rcs**, the device in a call says how it stands: the call (its channel), muted, deafened and the output volume;
///   again whenever one changes and every [beat] while it lasts, and `e: 1` once it has left. A state not heard again in
///   [stale] is taken as gone (that device closed, or lost the hub).
/// - **rcc**, another device asks the one in the call (`to`) to mute or unmute, deafen or undeafen, set the output
///   volume, or leave. Only this account's own devices are listened to, and only the one named does it.
/// - **rcq**, a device that has just started asks whether any other is in a call; one that is says so.
///
/// Switch to this device is joining the call here: the device in it is moved out by the call itself, as any device of
/// the same person coming into a call moves the last one out (VoiceSession's takeover, GMFB-50).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../net/hub_carrier.dart' show HubCarrier;
import '../net/net.dart';
import '../net/packet.dart';
import '../platform_info.dart';
import 'channels.dart';
import 'voice.dart';

/// How a call on another of your devices stands, as that device last said.
@immutable
class RemoteCallState {
  const RemoteCallState({required this.device, required this.deviceName, required this.channel, this.muted = false, this.deafened = false, this.volume = 100, this.locked = false, required this.heard});

  /// Which device is in the call, and what it is called ("Mac", "Android phone").
  final String device, deviceName;

  /// The call: what Switch to this device joins.
  final VoiceChannel channel;
  final bool muted, deafened;

  /// The output volume there, in percent (0 to VoiceSettings.maxVolume).
  final int volume;

  /// Muted by a moderator: unmuting from here does nothing, as it does nothing there.
  final bool locked;

  /// When it was last heard from.
  final DateTime heard;

  RemoteCallState copyWith({bool? muted, bool? deafened, int? volume, DateTime? heard}) => RemoteCallState(
        device: device,
        deviceName: deviceName,
        channel: channel,
        muted: muted ?? this.muted,
        deafened: deafened ?? this.deafened,
        volume: volume ?? this.volume,
        locked: locked,
        heard: heard ?? this.heard,
      );
}

/// The call as an envelope carries it: enough to join it from another device.
Map<String, Object> remoteChannelJson(VoiceChannel c) => {
      ...c.toJson(),
      if (c.group != null) 'g': c.group!,
      if (c.circle != null) 'c': c.circle!,
      if (c.blend) 'b': 1,
      if (c.adminsOnlyBy != null) 'a': c.adminsOnlyBy!,
    };

/// And read back.
VoiceChannel? remoteChannelOf(Object? j) {
  final c = VoiceChannel.fromJson(j);
  if (c == null || j is! Map) return null;
  return VoiceChannel(
    seed: c.seed,
    name: c.name,
    group: j['g'] is String ? j['g'] as String : null,
    mine: c.mine,
    owner: c.owner,
    kind: c.kind,
    circle: j['c'] is String ? j['c'] as String : null,
    blend: j['b'] == 1,
    adminsOnlyBy: j['a'] is String ? j['a'] as String : null,
  );
}

/// What this device says of itself to the others: "Mac", "Windows PC", "Android phone".
String thisDeviceWord() {
  if (PlatformInfo.isWeb) return 'browser';
  if (PlatformInfo.isMacOS) return 'Mac';
  if (PlatformInfo.isWindows) return 'Windows PC';
  if (PlatformInfo.isLinux) return 'Linux PC';
  if (PlatformInfo.isIOS) return 'iPhone';
  if (PlatformInfo.isAndroid) return 'Android phone';
  return 'other device';
}

/// What a call here is, as this device's own call stands: what [RemoteCall] says of it and does to it.
abstract class RemoteCallHere {
  /// The call this device is in now, with how it stands; null where it is in none.
  ({VoiceChannel channel, bool muted, bool deafened, bool locked, int volume})? get now;

  /// Told when any of it changes.
  Listenable get changes;

  void setMuted(bool on);
  void setDeafened(bool on);
  void setVolume(int percent);
  Future<void> leave();

  /// Comes into [channel] from this device, which moves the call here from the one in it.
  Future<void> join(VoiceChannel channel);
}

/// The app's: Voice's own call.
class _VoiceHere implements RemoteCallHere {
  Voice get _v => Voice.instance;

  @override
  ({VoiceChannel channel, bool muted, bool deafened, bool locked, int volume})? get now {
    final s = _v.session;
    if (s == null || !s.joined) return null;
    return (channel: s.channel, muted: s.muted, deafened: s.deafened, locked: s.locked, volume: _v.settings.outputVolume);
  }

  @override
  Listenable get changes => Listenable.merge([_v.shape, if (_v.app != null) _v.app!]);

  @override
  void setMuted(bool on) => _v.session?.setMuted(on);
  @override
  void setDeafened(bool on) => _v.session?.setDeafened(on);
  @override
  void setVolume(int percent) {
    _v.app?.set('voice_out_volume', '$percent');
    unawaited(_v.settingsChanged());
  }

  @override
  Future<void> leave() => _v.leave();
  @override
  Future<void> join(VoiceChannel channel) => _v.join(channel);
}

/// What [RemoteCall] sends through and who it is: the account's own devices through the hub and the account's own room.
/// A test gives its own.
abstract class RemoteCallPort {
  /// Which of the account's devices this is (HubCarrier.device), and what it is called.
  String get device;
  String get deviceName;

  /// Sends to this account's own other devices.
  Future<void> sendMine(Envelope envelope);
}

class _NetPort implements RemoteCallPort {
  @override
  String get device => HubCarrier.device;
  @override
  String get deviceName => thisDeviceWord();

  /// By the hub, and live in the account's own room (lib/net/own_room.dart), which reaches a device of the account on
  /// another relay: by the hub alone, a call on one could not be seen or worked from the other (found as the account's
  /// own room was made, 2026-12-07). Kept nowhere: how a call stands is nothing to a device that comes later, which
  /// asks ([RemoteCall.watch]).
  @override
  Future<void> sendMine(Envelope envelope) async {
    await Net.instance.sendMine(envelope, hubOnly: true, room: 'live');
  }
}

/// Tells this account's other devices how a call here stands and does what they ask of it; and keeps how a call on
/// another of them stands, for the remote control (lib/ui/remote_call_ui.dart).
class RemoteCall extends ChangeNotifier {
  RemoteCall({RemoteCallPort? port, RemoteCallHere? here, DateTime Function()? now})
      : _port = port ?? _NetPort(),
        _here = here ?? _VoiceHere(),
        _now = now ?? DateTime.now;

  static RemoteCall instance = RemoteCall();

  final RemoteCallPort _port;
  final RemoteCallHere _here;
  final DateTime Function() _now;

  /// How often a call here says it is still on; how long one elsewhere is believed without hearing so.
  static const beat = Duration(seconds: 20);
  static const stale = Duration(seconds: 55);

  /// Calls on the account's other devices, by device.
  final Map<String, RemoteCallState> _elsewhere = {};

  /// Calls put away from this device's screen ("Not now"), by device and call: shown again for the next call.
  final Set<String> _hidden = {};

  Timer? _beat, _send, _sweep;
  String? _said;
  bool _watching = false;

  /// The call on another device to show the remote control for: the latest heard, while this device is not in it
  /// itself and it hasn't been put away here.
  RemoteCallState? get shown {
    final here = _here.now?.channel.room;
    final calls = [
      for (final s in _elsewhere.values)
        if (s.channel.room != here && !_hidden.contains('${s.device}|${s.channel.room}')) s,
    ]..sort((a, b) => b.heard.compareTo(a.heard));
    return calls.firstOrNull;
  }

  /// Every call on another device, as last heard.
  List<RemoteCallState> get elsewhere => List.unmodifiable(_elsewhere.values);

  /// Begins following the call here, and asks the other devices whether one of them is in a call.
  void watch() {
    if (_watching) return;
    _watching = true;
    _here.changes.addListener(_changed);
    _sweep = Timer.periodic(const Duration(seconds: 10), (_) => _forget());
    _changed();
    // Asked once the hub is likely up, and once more in case it wasn't yet (an ask that can't go is dropped).
    for (final after in const [Duration(seconds: 3), Duration(seconds: 12)]) {
      Timer(after, () {
        if (_watching) unawaited(_port.sendMine(Envelope(kind: 'voice', body: {'t': 'rcq', 'd': _port.device})).catchError((_) {}));
      });
    }
  }

  @override
  void dispose() {
    if (_watching) _here.changes.removeListener(_changed);
    _beat?.cancel();
    _send?.cancel();
    _sweep?.cancel();
    super.dispose();
  }

  /// What this device's call is, as it would be said; null where it is in none.
  Map<String, Object>? _state() {
    final n = _here.now;
    if (n == null) return null;
    return {'c': remoteChannelJson(n.channel), 'm': n.muted ? 1 : 0, 'f': n.deafened ? 1 : 0, 'o': n.volume, if (n.locked) 'l': 1};
  }

  /// The call here changed (or may have): said at once, a moment after, so a run of changes is said once.
  void _changed() {
    _send?.cancel();
    _send = Timer(const Duration(milliseconds: 150), () => _say());
    // Joining a call elsewhere's room from here moves it here: the remote control for it goes.
    notifyListeners();
  }

  /// Says how the call here stands; nothing where it is as last said, unless [again] (the beat, an ask).
  void _say({bool again = false}) {
    final s = _state();
    if (s == null) {
      _beat?.cancel();
      _beat = null;
      if (_said == null) return;
      _said = null;
      unawaited(_port.sendMine(Envelope(kind: 'voice', body: {'t': 'rcs', 'd': _port.device, 'e': 1})).catchError((_) {}));
      return;
    }
    final words = '$s';
    if (words == _said && !again) return;
    _said = words;
    _beat ??= Timer.periodic(beat, (_) => _say(again: true));
    unawaited(_port.sendMine(Envelope(kind: 'voice', body: {'t': 'rcs', 'd': _port.device, 'n': _port.deviceName, ...s})).catchError((_) {}));
  }

  /// Puts away calls not heard from in [stale].
  void _forget() {
    final cut = _now().subtract(stale);
    final before = _elsewhere.length;
    _elsewhere.removeWhere((_, s) => s.heard.isBefore(cut));
    if (_elsewhere.length != before) notifyListeners();
  }

  /// A `voice` envelope with `t` rcs, rcc or rcq, from one of this account's own devices ([mine]); true where it was one.
  bool received(Map<String, Object?> b, {required bool mine}) {
    final t = b['t'];
    if (t != 'rcs' && t != 'rcc' && t != 'rcq') return false;
    final from = b['d'];
    // Only this account's own, and never this device's own word come back.
    if (!mine || from is! String || from.isEmpty || from == _port.device) return true;
    switch (t) {
      case 'rcq':
        if (_state() != null) _say(again: true);
      case 'rcs':
        _forget();
        if (b['e'] == 1) {
          if (_elsewhere.remove(from) != null) notifyListeners();
          return true;
        }
        final c = remoteChannelOf(b['c']);
        if (c == null) return true;
        final had = _elsewhere[from];
        _elsewhere[from] = RemoteCallState(
          device: from,
          deviceName: b['n'] is String && (b['n'] as String).isNotEmpty ? b['n'] as String : 'other device',
          channel: c,
          muted: b['m'] == 1,
          deafened: b['f'] == 1,
          volume: b['o'] is num ? (b['o'] as num).toInt() : 100,
          locked: b['l'] == 1,
          heard: _now(),
        );
        // A new call on that device is shown again, though the last one was put away.
        if (had != null && had.channel.room != c.room) _hidden.removeWhere((k) => k.startsWith('$from|'));
        notifyListeners();
      case 'rcc':
        if (b['to'] != _port.device) return true;
        final n = _here.now;
        if (n == null) return true;
        final v = b['v'];
        switch (b['c']) {
          case 'mute':
            _here.setMuted(v == true);
          case 'deafen':
            _here.setDeafened(v == true);
          case 'volume':
            if (v is num) _here.setVolume(v.toInt().clamp(0, 200));
          case 'leave':
            unawaited(_here.leave());
        }
    }
    return true;
  }

  /// Asks [s]'s device to do [command] (mute, deafen, volume, leave) with [value]; what is shown here changes at once,
  /// and is put right by that device's next word.
  void ask(RemoteCallState s, String command, [Object? value]) {
    final had = _elsewhere[s.device];
    if (had != null) {
      final next = switch (command) {
        'mute' => s.locked && value != true ? had : had.copyWith(muted: value == true),
        'deafen' => had.copyWith(deafened: value == true),
        'volume' => had.copyWith(volume: value is num ? value.toInt() : had.volume),
        _ => had,
      };
      if (command == 'leave') {
        _elsewhere.remove(s.device);
      } else {
        _elsewhere[s.device] = next;
      }
      notifyListeners();
    }
    unawaited(_port.sendMine(Envelope(kind: 'voice', body: {'t': 'rcc', 'd': _port.device, 'to': s.device, 'c': command, 'v': ?value})).catchError((_) {}));
  }

  /// Moves [s]'s call to this device: joins it here, and the device in it is moved out by the call.
  Future<void> switchHere(RemoteCallState s) async {
    _elsewhere.remove(s.device);
    notifyListeners();
    await _here.join(s.channel);
  }

  /// Puts [s] away from this device's screen until that device's next call.
  void hide(RemoteCallState s) {
    _hidden.add('${s.device}|${s.channel.room}');
    notifyListeners();
  }

  /// Forgets everything (a test's tearDown).
  @visibleForTesting
  void reset() {
    _elsewhere.clear();
    _hidden.clear();
    _said = null;
    notifyListeners();
  }
}
