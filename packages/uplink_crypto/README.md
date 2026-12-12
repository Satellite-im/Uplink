# uplink_crypto

Uplink's message cryptography, in plain Dart: no Flutter, nothing beyond Dart's own library and a few published
packages. It is what seals every message, file and backup in [Uplink](https://uplinkmessenger.com), split out of the
app on 2026-12-10 as its book's first chapter says it was designed to be.

| File | What it is |
|---|---|
| `crypto.dart` | Keys, the seal (one-off P-256 key, HKDF, AES-256-GCM), signatures, hashing, hex |
| `forward_secrecy.dart` | Prekeys per device, sealing to each, the hybrid ML-KEM-768 + P-256 exchange, and its worker isolate |
| `ml_kem.dart`, `ml_kem_native*.dart`, `keccak.dart` | ML-KEM-768 (FIPS 203) in Dart, handed to Uplink's Rust core (libcrux) where it is there |
| `fast_gcm*.dart` | AES-256-GCM quicker than pointycastle's, on 64-bit and in a browser |
| `file_seal*.dart` | Files sealed in runs, off the screen's thread |
| `packet.dart` | The packet a sealed envelope travels in |
| `seen.dart` | Which envelopes came before, kept a month, so one sent again is known for a second copy |
| `signer.dart` | `NetSigner`: a name, a public key and a way to sign, wherever the private key is kept |
| `account_crypto.dart`, `bip39_words.dart`, `argon2_browser*.dart`, `gzip*.dart` | The account: recovery words, the keys made from them, the password-sealed backup |
| `aside*.dart` | Heavy work on another isolate, or in place in a browser |

The native ML-KEM is looked for where Uplink's apps carry the Rust core
([uplink-p2p](https://github.com/UplinkMessenger/uplink-p2p), `ghost_p2p`), or where `GHOST_P2P_LIB` names it outside
a release build. Without it, the Dart one does the work and gives the same bytes.

```
dart pub get
dart test
```

The tests hold the code to published vectors (`test/vectors`: ML-KEM-768's and Argon2id's). How it fits together is in
[Uplink: Under the Hood](https://uplinkmessenger.com/docs/under_the_hood/), Part Two.

MIT licence.
