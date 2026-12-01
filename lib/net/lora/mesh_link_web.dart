import 'lora_carrier.dart';

/// A browser opens no sockets or ports: no LoRa route there.
MeshLink? tcpMeshLink(String where) => null;
MeshLink? meshLinkFor(String where) => null;
Future<List<String>> boardPlaces() async => const [];
