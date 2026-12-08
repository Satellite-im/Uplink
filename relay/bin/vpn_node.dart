import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ghost_relay/settings_file.dart';
import 'package:ghost_relay/files_roster.dart';
import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/vpn_node.dart';

/// A VPN node (lib/vpn_node.dart), run as `ghost-vpn.service` beside `wg0`. Its settings, from its environment file
/// (`/etc/ghost-vpn/env`) or the process's:
///
/// - `GHOST_VPN_CODE`: this node's code in the authority's list (`ewr`).
/// - `GHOST_VPN_NODE_KEY`: its own P-256 private key, 64 hex digits (its public key goes in the authority's list).
/// - `GHOST_VPN_AUTHORITY`: the authority's `/vpn` address (`https://satellite.im/vpn`).
/// - `GHOST_VPN_AUTHORITY_KEY`: the authority's public key, base64 of 33 bytes.
/// - `GHOST_VPN_SUBNET`: 1 to 250, its block 10.64.N.0/24.
/// - `GHOST_VPN_SERVER`: the interface's WireGuard public key; `GHOST_VPN_ENDPOINT`: `host:port` devices dial.
/// - `GHOST_VPN_IFACE` (wg0), `GHOST_VPN_DNS` (Quad9: 9.9.9.9, 149.112.112.112), `PORT` (18790), `--data` (/var/lib/ghost-vpn).
Future<void> main(List<String> args) async {
  String option(String name, String fallback) {
    final at = args.indexOf('--$name');
    return at >= 0 && at + 1 < args.length ? args[at + 1] : fallback;
  }

  final file = File(option('env', '/etc/ghost-vpn/env'));
  final env = mergedSettings(file.existsSync() ? parseSettings(file.readAsStringSync()) : const {}, Platform.environment);
  String need(String name) {
    final v = (env[name] ?? '').trim();
    if (v.isEmpty) {
      stderr.writeln('vpn-node: $name is not set');
      exit(2);
    }
    return v;
  }

  final keyHex = need('GHOST_VPN_NODE_KEY').toLowerCase();
  final authorityKey = base64Decode(need('GHOST_VPN_AUTHORITY_KEY'));
  final subnet = int.tryParse(need('GHOST_VPN_SUBNET'));
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(keyHex) || !P256.isKey(authorityKey) || subnet == null || subnet < 1 || subnet > 250) {
    stderr.writeln('vpn-node: GHOST_VPN_NODE_KEY, GHOST_VPN_AUTHORITY_KEY or GHOST_VPN_SUBNET is not as it should be');
    exit(2);
  }
  final authority = Uri.parse(need('GHOST_VPN_AUTHORITY'));
  if (authority.scheme != 'https') {
    stderr.writeln('vpn-node: GHOST_VPN_AUTHORITY must be https');
    exit(2);
  }
  final data = Directory(option('data', '/var/lib/ghost-vpn'))..createSync(recursive: true);
  final node = VpnNodeService(
    code: need('GHOST_VPN_CODE'),
    key: FilesRoster.unhex(keyHex),
    authorityKey: authorityKey,
    authority: authority,
    subnet: subnet,
    server: need('GHOST_VPN_SERVER'),
    endpoint: need('GHOST_VPN_ENDPOINT'),
    iface: (env['GHOST_VPN_IFACE'] ?? '').trim().isEmpty ? 'wg0' : env['GHOST_VPN_IFACE']!.trim(),
    dns: (env['GHOST_VPN_DNS'] ?? '').trim().isEmpty ? '9.9.9.9, 149.112.112.112' : env['GHOST_VPN_DNS']!.trim(),
    dataDir: data,
  );
  final port = int.parse(env['PORT'] ?? '18790');
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('vpn-node: ${node.code} on 127.0.0.1:$port');
  var ticking = false;
  Timer.periodic(VpnNodeService.every, (_) async {
    if (ticking) return;
    ticking = true;
    try {
      await node.tick();
    } catch (e) {
      stderr.writeln('vpn-node: ${'$e'.split('\n').first}');
    } finally {
      ticking = false;
    }
  });
  await for (final r in server) {
    unawaited(node.handle(r).catchError((Object e) {
      stderr.writeln('vpn-node: ${'$e'.split('\n').first}');
    }));
  }
}
