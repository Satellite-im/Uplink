/// The link to a Meshtastic board over the network (mesh_link_io.dart): a TCP socket where there is dart:io, none in a
/// browser, which then has no LoRa route.
library;

export 'mesh_link_io.dart' if (dart.library.js_interop) 'mesh_link_web.dart';
