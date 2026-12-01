/// The link to a Meshtastic board, from where the person said it is (LoraCarrier.hostChoice): TCP to a board on the
/// network, a serial port on a computer, or the board plugged into an Android phone by USB (mesh_link_io.dart). None in
/// a browser, which then has no LoRa route.
library;

export 'mesh_link_io.dart' if (dart.library.js_interop) 'mesh_link_web.dart';
