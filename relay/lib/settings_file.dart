/// The relay's settings in a file of its own (Matt, 2026-12-06: "ship a binary with the app people can download and run
/// which generates a config file with standard values that will connect it to our network"): `relay.env`, one
/// `NAME=value` a line as deploy/relay.env.example writes them, read as the relay starts. A variable set in the
/// environment is taken over the file's, so a service's own settings still win.
///
/// `relay init` writes the file with [standardSettings]: linked with Uplink's official relays and with nobody else,
/// kept linked to the box, and what is held for people away kept on disk. The first start with no file, no `--config`
/// and no `GHOST_` variable set writes it too, so a downloaded relay joins the network as it is.
library;

import 'dart:io';

/// The hubs of Uplink's official relays, as `GHOST_FED_ALLOW` takes them (the app's lib/net/official_relays.dart).
const officialRelayHosts = [
  'deepspaceshipping.co',
  'sea.deepspaceshipping.co',
  'ewr.deepspaceshipping.co',
  'sao.deepspaceshipping.co',
  'fra.deepspaceshipping.co',
  'waw.deepspaceshipping.co',
  'jnb.deepspaceshipping.co',
  'bom.deepspaceshipping.co',
  'nrt.deepspaceshipping.co',
  'syd.deepspaceshipping.co',
  // The box's names from before, which its people's records may still name.
  'satellite.im',
  'gogho.st',
];

/// The file's name where none is given.
const settingsFileName = 'relay.env';

/// What a `NAME=value` file says: lines starting with `#` and blank ones passed over, a value's surrounding quotes taken
/// off, a name that isn't one (letters, digits, `_`, not starting with a digit) passed over.
Map<String, String> parseSettings(String text) {
  final out = <String, String>{};
  final name = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final at = line.indexOf('=');
    if (at <= 0) continue;
    final k = line.substring(0, at).trim();
    var v = line.substring(at + 1).trim();
    if (!name.hasMatch(k)) continue;
    if (v.length >= 2 && ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'")))) v = v.substring(1, v.length - 1);
    out[k] = v;
  }
  return out;
}

/// The settings the relay runs with: [file]'s, then the environment's over them.
Map<String, String> mergedSettings(Map<String, String> file, Map<String, String> environment) => {...file, ...environment};

/// The host [typed] names (`relay.example.com`, `https://relay.example.com`, `wss://relay.example.com/hub`), as
/// `GHOST_PUBLIC_HUB` takes it: `wss://<host>/hub`. Null where it names none.
String? publicHubFrom(String typed) {
  var t = typed.trim();
  if (t.isEmpty) return null;
  if (!t.contains('://')) t = 'wss://$t';
  final u = Uri.tryParse(t);
  if (u == null || u.host.isEmpty || !RegExp(r'^[a-z0-9.-]+$').hasMatch(u.host.toLowerCase())) return null;
  final port = u.hasPort && u.port != 443 && u.port != 80 ? ':${u.port}' : '';
  final scheme = u.scheme == 'ws' || u.scheme == 'http' ? 'ws' : 'wss';
  return '$scheme://${u.host.toLowerCase()}$port/hub';
}

/// The standard settings, as a file: linked with Uplink's official relays and no other, kept linked to the box, held
/// packets kept on disk, listening on [port]. With [publicHub] (`wss://relay.example.com/hub`) other relays can pass
/// its people's packets to it, and people add it in the app by that address; without, it is said how to set it.
String standardSettings({String? publicHub, int port = 8787, DateTime? now}) {
  final when = (now ?? DateTime.now()).toUtc().toIso8601String().substring(0, 10);
  return '''
# Uplink relay settings, written by `relay init` on $when. One NAME=value a line; lines starting with # are ignored.
# Every variable the relay reads, and what each does: deploy/relay.env.example in github.com/Satellite-im/uplink-relay.
# A variable set in the environment is taken over this file's.

# Where it listens. It speaks plain ws:// here: put a web server holding a certificate in front of it (Caddy does this
# in two lines: "relay.example.com { reverse_proxy 127.0.0.1:$port }"), so apps reach it at wss://.
PORT=$port

# This relay's own hub address as the world reaches it. People add your relay in Uplink (Settings › Routes › Relay
# server › Your relays) by this address, and Uplink's relays pass messages to it there.
${publicHub == null ? '# GHOST_PUBLIC_HUB=wss://relay.example.com/hub' : 'GHOST_PUBLIC_HUB=$publicHub'}

# Linked with Uplink's network: with Uplink's official relays and no other, so friends on any of them reach your
# relay's people and theirs reach them. "open" links with any relay that proves its key (but GHOST_FED_BLOCK's).
GHOST_FED=list
GHOST_FED_ALLOW=${officialRelayHosts.join(',')}

# Kept linked to Uplink's relay in Seattle all the time, so the link is there before the first message.
GHOST_FED_KEEP=deepspaceshipping.co

# What waits for people who are away is kept on this machine's disk too, sealed, so a restart loses none of it.
GHOST_HUB_KEEP_HELD=1
''';
}

/// Where the settings file is: `--config <file>` where given, else `relay.env` in the folder the relay was started in.
File settingsFileFor(List<String> args) {
  final at = args.indexOf('--config');
  if (at >= 0 && at + 1 < args.length) return File(args[at + 1]);
  return File(settingsFileName);
}

/// Whether [environment] sets anything the relay reads (a `GHOST_` variable, or `PORT`): a service set up by hand, which
/// a first start doesn't write a file for.
bool environmentSaysAnything(Map<String, String> environment) => environment.keys.any((k) => k.startsWith('GHOST_') || k == 'PORT');
