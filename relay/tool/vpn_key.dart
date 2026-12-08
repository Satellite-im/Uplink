import 'dart:convert';
import 'dart:math';

import 'package:ghost_relay/p256.dart';
import 'package:ghost_relay/sha256.dart';

/// A new P-256 key for the VPN: the authority's (GHOST_VPN_KEY) or a node's (GHOST_VPN_NODE_KEY). Prints
/// `KEY=<64 hex digits>` and `PUBLIC=<base64 of 33 bytes>` (the authority's for each node's GHOST_VPN_AUTHORITY_KEY;
/// a node's for its `key` in vpn_nodes.json). Keep the first where only root reads it.
void main() {
  final r = Random.secure();
  List<int> scalar;
  do {
    scalar = List.generate(32, (_) => r.nextInt(256));
  } while (BigInt.parse(hexOf(scalar), radix: 16) >= P256.n || scalar.every((b) => b == 0));
  print('KEY=${hexOf(scalar)}');
  print('PUBLIC=${base64Encode(P256.publicOf(scalar))}');
}
