/// The keys a Windows or Linux update must be signed with to be put in place by itself (lib/desktop/updates.dart,
/// [UpdateSignature]): P-256 public keys, 33 bytes compressed, in hex. Written by `node tool/update-key.mjs`, which
/// makes the private half on the Mac the releases are published from (`~/.config/uplink/update-signing-key.pem`) and
/// adds its public half here; tool/release-windows.mjs and tool/release-linux.mjs sign windows.json and linux.json
/// with it, and refuse to publish without it.
///
/// More than one may be listed, so a key can be replaced: list the new one beside the old, release, and only then take
/// the old one out. With none listed, no Windows or Linux copy updates itself: it says a newer version is out and to
/// download it from satellite.im (the Stage 1 security baseline, 2026-12-01: "Gate or disable unsigned Windows/Linux
/// automatic installation until independently signed metadata and platform verification exist").
const updateKeys = <String>[
  '03b47a97f6a438d3ac0e3f3904393837ab7e2eda178d0479a98e8690f014ffdce2',
];
