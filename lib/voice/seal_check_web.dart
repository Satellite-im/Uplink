import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:uplink_crypto/signer.dart';
import 'package:web/web.dart' as web;

import 'p256_check.dart';

/// One signature to check: the key it should be (33 bytes), what was signed, and the signature (r then s).
typedef SealJob = ({Uint8List key, Uint8List bytes, Uint8List sig});

/// Whether each of [jobs] holds, by the browser's own ECDSA (WebCrypto): Dart's arithmetic compiled to JavaScript takes
/// hundreds of milliseconds a signature, the browser's well under one. A browser without it (a page not served over
/// https) checks in Dart, slowly.
Future<List<bool>> checkSeals(List<SealJob> jobs) => Future.wait([for (final j in jobs) _check(j)]);

Future<bool> _check(SealJob j) async {
  final subtle = _subtle;
  if (subtle == null) return P256.verify(j.key, j.bytes, j.sig);
  try {
    final key = await _keyOf(subtle, j.key);
    if (key == null) return false;
    final ok = await subtle.verify(_object({'name': 'ECDSA'.toJS, 'hash': 'SHA-256'.toJS}), key, j.sig.toJS, j.bytes.toJS).toDart;
    return (ok as JSBoolean).toDart;
  } catch (_) {
    return P256.verify(j.key, j.bytes, j.sig);
  }
}

/// WebCrypto's, where the page has it: read from the global object so it is found in a worker too.
web.SubtleCrypto? get _subtle {
  try {
    final crypto = globalContext['crypto'];
    if (crypto == null) return null;
    final subtle = (crypto as JSObject)['subtle'];
    return subtle == null ? null : subtle as web.SubtleCrypto;
  } catch (_) {
    return null;
  }
}

JSObject _object(Map<String, JSAny?> fields) {
  final o = JSObject();
  fields.forEach((name, value) => o[name] = value);
  return o;
}

/// Each key as the browser holds it, by the key (hex), the newest [_mostKeys]: WebCrypto takes a point whole, so the
/// compressed key is opened out once (P256.uncompressed) and kept.
final Map<String, Future<web.CryptoKey?>> _keys = {};
const _mostKeys = 256;

Future<web.CryptoKey?> _keyOf(web.SubtleCrypto subtle, Uint8List key) {
  final name = [for (final b in key) b.toRadixString(16).padLeft(2, '0')].join();
  final had = _keys.remove(name);
  if (had != null) return _keys[name] = had;
  if (_keys.length >= _mostKeys) _keys.remove(_keys.keys.first);
  return _keys[name] = () async {
    final point = P256.uncompressed(key);
    if (point == null) return null;
    try {
      return await subtle.importKey('raw', point.toJS, _object({'name': 'ECDSA'.toJS, 'namedCurve': 'P-256'.toJS}), false, ['verify'.toJS].toJS).toDart;
    } catch (_) {
      return null;
    }
  }();
}

/// A key held in Dart takes some 190 ms a signature once compiled to JavaScript (measured in node on a Mac,
/// 2026-12-11), with the page held still meanwhile: waited for instead, as a phone's keystore is ([signSeal]).
const sealsAtOnce = false;

/// [signer]'s signature over [bytes], by the browser's own ECDSA where its key is held in Dart (this app's is, in a
/// browser) and the browser takes it; in Dart otherwise. The same 64 bytes either way: r, then s.
Future<Uint8List> signSeal(NetSigner signer, Uint8List bytes) async {
  final subtle = _subtle;
  if (subtle != null && signer is KeysSigner) {
    try {
      final key = await _ownKeyOf(subtle, signer);
      final got = await subtle.sign(_object({'name': 'ECDSA'.toJS, 'hash': 'SHA-256'.toJS}), key, bytes.toJS).toDart;
      final sig = (got as JSArrayBuffer).toDart.asUint8List();
      if (sig.length == 64) return sig;
    } catch (_) {}
  }
  return signer.sign(bytes);
}

/// This device's own key as the browser holds it, imported once for as long as it is the same one: for signing only,
/// and not to be read back out.
Future<web.CryptoKey> _ownKeyOf(web.SubtleCrypto subtle, KeysSigner signer) {
  final name = signer.id, had = _ownKey;
  if (had != null && had.name == name) return had.key;
  final point = P256.uncompressed(signer.publicKey)!;
  String part(List<int> b) => base64Url.encode(b).replaceAll('=', '');
  final jwk = _object({
    'kty': 'EC'.toJS,
    'crv': 'P-256'.toJS,
    'x': part(point.sublist(1, 33)).toJS,
    'y': part(point.sublist(33)).toJS,
    'd': part(signer.keys.scalar).toJS,
  });
  final key = subtle.importKey('jwk', jwk, _object({'name': 'ECDSA'.toJS, 'namedCurve': 'P-256'.toJS}), false, ['sign'.toJS].toJS).toDart;
  _ownKey = (name: name, key: key);
  return key;
}

({String name, Future<web.CryptoKey> key})? _ownKey;
