import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:ghost_messaging/invites/link_relay.dart' show LinkRelay;
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// The relay a space made with the SDK is on where its link names none: the SDK's own default
/// (uplink-sdk/web/src/model.ts DEFAULT_HUB).
const sdkDefaultHub = 'wss://satellite.im/hub';

/// A space made with the SDK (a website's chat, `<uplink-chat>`), looked after here by its link and its owner's key:
/// the key the site made it with, which is not this account's, so the space is opened as that owner.
class SdkSpace {
  SdkSpace({required this.id, required this.link, required this.keyHex, required this.as, this.hub});

  /// This entry's own id, for the sidebar.
  final String id;

  /// The space's link, as the site shares it.
  final String link;

  /// The owner's key, 64 hex digits. Kept only in this computer's file ([SdkSpaces]).
  final String keyHex;

  /// The name messages posted from here go under (the SDK dashboard's "Post as", Team by default).
  String as;

  /// A relay given by hand in place of the link's (the SDK dashboard's "Hub").
  final String? hub;

  late final VoiceChannel space = VoiceChannel.fromLink(link)!;

  /// The relay its link names, where it names one.
  String? get relay => LinkRelay.split(link).relay;

  String get hubUrl => (hub != null && hub!.isNotEmpty) ? hub! : (relay != null ? 'wss://$relay/hub' : sdkDefaultHub);

  /// The owner's id, from their key.
  String get ownerId => NetKeys.fromScalar(NetCrypto.unhex(keyHex)).id;

  HubCarrier? _hub;
  HangoutRoom? _room;

  /// The space's chat and roles, opened as its owner: made on first need, the same room each time after.
  HangoutRoom room() {
    final had = _room;
    if (had != null) return had;
    final signer = KeysSigner(NetKeys.fromScalar(NetCrypto.unhex(keyHex)));
    final hub = _hub = HubCarrier(url: hubUrl, signer: signer);
    unawaited(hub.start());
    final r = _room = HangoutRoom(channel: space, route: HubVoiceRoute(hub), name: as, signer: signer);
    unawaited(r.open());
    return r;
  }

  /// Leaves the room and the relay.
  Future<void> close() async {
    final r = _room;
    final h = _hub;
    _room = null;
    _hub = null;
    await r?.close();
    await h?.stop();
  }

  Map<String, Object?> toJson() => {'id': id, 'link': link, 'key': keyHex, 'as': as, if (hub != null) 'hub': hub};

  static SdkSpace? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], link = j['link'], key = j['key'], as = j['as'], hub = j['hub'];
    if (id is! String || link is! String || key is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(key)) return null;
    if (VoiceChannel.fromLink(link) == null) return null;
    return SdkSpace(id: id, link: link, keyHex: key, as: as is String && as.isNotEmpty ? as : 'Team', hub: hub is String ? hub : null);
  }
}

/// Why a link and key can't be added; null where they can.
String? sdkSpaceProblem(String link, String keyHex) {
  final s = VoiceChannel.fromLink(link.trim());
  if (s == null) return 'That isn\'t a space\'s link.';
  if (s.owner.isEmpty) return 'That space has no owner, so everyone in it is a member and there is nothing to manage.';
  final k = keyHex.trim().toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(k)) return 'A key is 64 hex digits (0–9, a–f).';
  final NetKeys keys;
  try {
    keys = NetKeys.fromScalar(NetCrypto.unhex(k));
  } catch (_) {
    return 'That key can\'t be used.';
  }
  if (NetCrypto.hex(keys.public) != s.owner) return 'That key isn\'t this space\'s owner\'s. Use the key the space was made with.';
  return null;
}

/// Where the SDK spaces are kept, owners' keys and all: a file only the computer's person may read
/// (sdk_keep_io.dart), or the browser's sealed store (sdk_keep_web.dart).
abstract class SdkKeep {
  Future<String?> read();
  Future<void> write(String json);
}

/// The SDK spaces looked after here, kept by an [SdkKeep]: it holds their owners' keys.
class SdkSpaces extends ChangeNotifier {
  SdkSpaces._();
  static final SdkSpaces instance = SdkSpaces._();

  SdkKeep? _keep;
  final List<SdkSpace> _all = [];

  List<SdkSpace> get all => List.unmodifiable(_all);

  SdkSpace? byId(String id) => _all.where((s) => s.id == id).firstOrNull;

  /// Reads what [keep] has.
  Future<void> load(SdkKeep keep) async {
    _keep = keep;
    _all.clear();
    try {
      final text = await keep.read();
      if (text != null) {
        final j = jsonDecode(text);
        if (j is List) {
          for (final e in j) {
            final s = SdkSpace.fromJson(e);
            if (s != null) _all.add(s);
          }
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  /// Adds the space at [link] with its owner's [keyHex]; its id, or the same space's where it was added before.
  /// Throws [ArgumentError] with [sdkSpaceProblem]'s words where they can't be added.
  Future<String> add(String link, String keyHex, {String as = 'Team', String? hub}) async {
    final problem = sdkSpaceProblem(link, keyHex);
    if (problem != null) throw ArgumentError(problem);
    final space = VoiceChannel.fromLink(link.trim())!;
    final had = _all.where((s) => s.space.seed == space.seed).firstOrNull;
    if (had != null) return had.id;
    final s = SdkSpace(id: space.seed.substring(0, 12), link: link.trim(), keyHex: keyHex.trim().toLowerCase(), as: as.trim().isEmpty ? 'Team' : as.trim(), hub: hub?.trim().isEmpty ?? true ? null : hub!.trim());
    _all.add(s);
    await _save();
    notifyListeners();
    return s.id;
  }

  /// Forgets [id] here (the space itself goes on, and its key is only taken off this computer).
  Future<void> remove(String id) async {
    final s = byId(id);
    if (s == null) return;
    _all.remove(s);
    await s.close();
    await _save();
    notifyListeners();
  }

  /// Changes the name posts from here go under.
  Future<void> rename(String id, String as) async {
    final s = byId(id);
    if (s == null || as.trim().isEmpty) return;
    s.as = as.trim();
    s._room?.name = s.as;
    await _save();
    notifyListeners();
  }

  Future<void> _save() async => _keep?.write(jsonEncode([for (final s in _all) s.toJson()]));

  @visibleForTesting
  void clearForTest() {
    _all.clear();
    _keep = null;
  }
}

/// A new space for a website, as the SDK makes one (uplink-sdk/js/src/space.ts Space.create): a texting space named
/// [name] whose owner is a new key, on [relay] where one is given (its host, as a link names it). Its link, and the
/// owner's key, which is the only way to look after it: kept nowhere until it is added.
({String link, String keyHex}) makeSdkSpace(String name, {String relay = ''}) {
  final keys = NetKeys.generate();
  final space = VoiceChannel(seed: NetCrypto.hex(NetCrypto.randomBytes(32)), name: name.trim().isEmpty ? 'Chat' : name.trim(), owner: NetCrypto.hex(keys.public), kind: SpaceKind.text);
  final host = relay.trim().replaceFirst(RegExp(r'^wss?://'), '').replaceFirst(RegExp(r'/.*$'), '').toLowerCase();
  final bare = LinkRelay.split(space.link).link;
  return (link: host.isEmpty ? bare : '$bare@$host', keyHex: NetCrypto.hex(keys.scalar));
}
