import 'remote_relay.dart';

/// In a browser: no relay on another device is managed from here (pairing says this build can't).
RelayManageLink? makeManageLink() => null;

String? pairingVia(String typed) => null;
