//! ML-KEM-768 (NIST FIPS 203, August 2024) for forward secrecy's one-off keys (lib/net/forward_secrecy.dart): the
//! three things lib/net/ml_kem.dart does in pure Dart, which the app still uses wherever this library is not there (a
//! browser, an iPhone, a library from before this), and which the tests hold this to, byte for byte.
//!
//! The work is Cryspen's libcrux-ml-kem (formally verified; nothing in it branches on or indexes by a secret; Neon on
//! arm64, AVX2 on x86-64 where the processor has it). What is here is what FIPS 203 asks around it, done as the Dart
//! one does it:
//! - a key pair only from its seed, d || z (ML-KEM.KeyGen_internal): the app makes the 64 random bytes and keeps them
//!   rather than the 2400-byte key;
//! - encapsulation only to a key that passes section 7.2's check (every coefficient below q), with the message m the
//!   caller gives (ML-KEM.Encaps_internal): the app's own secure random makes it;
//! - decapsulation only with a key that passes section 7.3's hash check (the H(ek) it holds is its ek's), every time;
//!   a ciphertext that was changed gives the implicit rejection value J(z || c), never an error.
//!
//! Every copy of a secret this file holds (the seed, the message, the decapsulation key, the shared secret, and the
//! key pair as libcrux hands it back) is written over before it is let go. What libcrux leaves in its own stack
//! frames is not: it makes no promise of that, and nothing outside it can reach them.

use libcrux_ml_kem::mlkem768::{self, MlKem768Ciphertext, MlKem768KeyPair, MlKem768PrivateKey, MlKem768PublicKey};
use zeroize::Zeroize;

/// Sizes, FIPS 203 table 3 for ML-KEM-768; the seed is d || z, the message m.
pub const SEED_BYTES: usize = 64;
pub const ENCAPSULATION_KEY_BYTES: usize = 1184;
pub const DECAPSULATION_KEY_BYTES: usize = 2400;
pub const CIPHERTEXT_BYTES: usize = 1088;
pub const SHARED_SECRET_BYTES: usize = 32;
pub const MESSAGE_BYTES: usize = 32;

/// What the C functions (`ghost_mlkem768_*`, src/ffi.rs) answer.
pub const OK: i32 = 0;
/// The key fails FIPS 203's check: an encapsulation key with a coefficient of q or more (section 7.2), or a
/// decapsulation key whose H(ek) is not its encapsulation key's (section 7.3).
pub const BAD_KEY: i32 = -1;
/// A pointer was null.
pub const MALFORMED: i32 = -2;
/// A bug in the library was caught.
pub const PANICKED: i32 = -6;

/// A key FIPS 203 section 7 turns away.
#[derive(Debug, PartialEq, Eq)]
pub struct BadKey;

/// ML-KEM.KeyGen_internal(d, z), with `seed` = d || z: the encapsulation key into `ek`, the decapsulation key
/// (dk_PKE || ek || H(ek) || z) into `dk`.
pub fn keypair(seed: &[u8; SEED_BYTES], ek: &mut [u8; ENCAPSULATION_KEY_BYTES], dk: &mut [u8; DECAPSULATION_KEY_BYTES]) {
    let mut randomness = *seed;
    let mut pair = mlkem768::generate_key_pair(randomness);
    randomness.zeroize();
    ek.copy_from_slice(pair.pk());
    dk.copy_from_slice(pair.sk());
    wipe_pair(&mut pair);
}

/// ML-KEM.Encaps_internal(ek, m), after section 7.2's check of `ek`: the ciphertext into `ct`, the shared secret into
/// `ss`. Neither is written where the key is turned away.
pub fn encapsulate(
    ek: &[u8; ENCAPSULATION_KEY_BYTES],
    m: &[u8; MESSAGE_BYTES],
    ct: &mut [u8; CIPHERTEXT_BYTES],
    ss: &mut [u8; SHARED_SECRET_BYTES],
) -> Result<(), BadKey> {
    let key = MlKem768PublicKey::from(ek);
    // ByteEncode12(ByteDecode12(ek)) == ek: every coefficient below q. (Its length is the type's.)
    if !mlkem768::validate_public_key(&key) {
        return Err(BadKey);
    }
    let mut randomness = *m;
    let (ciphertext, mut secret) = mlkem768::encapsulate(&key, randomness);
    randomness.zeroize();
    ct.copy_from_slice(ciphertext.as_slice());
    ss.copy_from_slice(&secret);
    secret.zeroize();
    Ok(())
}

/// ML-KEM.Decaps(dk, c), after section 7.3's hash check of `dk`: the shared secret into `ss`, or, for a ciphertext
/// that is not the one the key's encapsulation makes, J(z || c). Nothing is written where the key is turned away.
pub fn decapsulate(dk: &[u8; DECAPSULATION_KEY_BYTES], ct: &[u8; CIPHERTEXT_BYTES], ss: &mut [u8; SHARED_SECRET_BYTES]) -> Result<(), BadKey> {
    let mut key = MlKem768PrivateKey::from(dk);
    let ciphertext = MlKem768Ciphertext::from(ct);
    // H(ek) as dk holds it against H of the ek it holds (libcrux reads no more of the ciphertext than its length).
    let answer = if mlkem768::validate_private_key(&key, &ciphertext) {
        let mut secret = mlkem768::decapsulate(&key, &ciphertext);
        ss.copy_from_slice(&secret);
        secret.zeroize();
        Ok(())
    } else {
        Err(BadKey)
    };
    key[0..DECAPSULATION_KEY_BYTES].zeroize();
    answer
}

/// Writes zeros over a key pair as libcrux hands it back, where it lies, without moving it first (a move would leave
/// a copy behind).
fn wipe_pair(pair: &mut MlKem768KeyPair) {
    // SAFETY: an `MlKem768KeyPair` is two structs of one byte array each, with no pointer, no `Drop` and nothing that
    // all zeros would break; `pair` is borrowed mutably, so nothing else reads it while it is written.
    unsafe { zeroize::zeroize_flat_type(pair as *mut MlKem768KeyPair) }
}

#[cfg(test)]
mod tests {
    //! Held to Go 1.26's crypto/mlkem through test/vectors/ml_kem_768.json (tool/ml_kem_vectors.go writes it; the
    //! Dart one, test/ml_kem_test.dart, is held to the same file), and to RustCrypto's SHAKE for the implicit rejection
    //! value and Go's accumulated test. Then the C functions themselves, as the Dart side calls them.

    use super::*;
    use crate::ffi::{ghost_mlkem768_decaps, ghost_mlkem768_encaps, ghost_mlkem768_keypair};
    use serde_json::Value;
    use shake::{ExtendableOutput, Shake128, Shake256, Update, XofReader};

    /// The vectors, read where the repository keeps them (two folders up from this crate).
    fn vectors() -> Value {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../test/vectors/ml_kem_768.json");
        let text = std::fs::read_to_string(path).unwrap_or_else(|e| panic!("the ML-KEM vectors at {path}: {e}"));
        serde_json::from_str(&text).expect("the ML-KEM vectors are JSON")
    }

    fn unhex(value: &Value) -> Vec<u8> {
        let s = value.as_str().expect("hex");
        assert_eq!(s.len() % 2, 0, "hex of an odd length");
        (0..s.len()).step_by(2).map(|i| u8::from_str_radix(&s[i..i + 2], 16).expect("hex")).collect()
    }

    fn array<const N: usize>(value: &Value) -> [u8; N] {
        unhex(value).try_into().unwrap_or_else(|v: Vec<u8>| panic!("{} bytes where {N} were wanted", v.len()))
    }

    fn keys_from(seed: &[u8; SEED_BYTES]) -> ([u8; ENCAPSULATION_KEY_BYTES], [u8; DECAPSULATION_KEY_BYTES]) {
        let (mut ek, mut dk) = ([0u8; ENCAPSULATION_KEY_BYTES], [0u8; DECAPSULATION_KEY_BYTES]);
        keypair(seed, &mut ek, &mut dk);
        (ek, dk)
    }

    fn encaps(ek: &[u8; ENCAPSULATION_KEY_BYTES], m: &[u8; MESSAGE_BYTES]) -> Result<([u8; CIPHERTEXT_BYTES], [u8; SHARED_SECRET_BYTES]), BadKey> {
        let (mut ct, mut ss) = ([0u8; CIPHERTEXT_BYTES], [0u8; SHARED_SECRET_BYTES]);
        encapsulate(ek, m, &mut ct, &mut ss).map(|()| (ct, ss))
    }

    fn decaps(dk: &[u8; DECAPSULATION_KEY_BYTES], ct: &[u8; CIPHERTEXT_BYTES]) -> Result<[u8; SHARED_SECRET_BYTES], BadKey> {
        let mut ss = [0u8; SHARED_SECRET_BYTES];
        decapsulate(dk, ct, &mut ss).map(|()| ss)
    }

    /// J(z || c) = SHAKE256(z || c, 32), as RustCrypto makes it.
    fn rejection(z: &[u8], c: &[u8]) -> [u8; 32] {
        let mut xof = Shake256::default();
        xof.update(z);
        xof.update(c);
        let mut out = [0u8; 32];
        xof.finalize_xof().read(&mut out);
        out
    }

    #[test]
    fn keys_encapsulations_and_rejections_are_gos() {
        let file = vectors();
        assert!(file["made_by"].as_str().unwrap().contains("go1.26"));
        let keys = file["keys"].as_array().unwrap();
        assert!(keys.len() >= 6);
        assert!(keys.iter().any(|k| k["most_xof_blocks"] == 4), "a key whose matrix needs a fourth SHAKE128 block");
        for k in keys {
            let seed: [u8; SEED_BYTES] = array(&k["seed"]);
            let (ek, dk) = keys_from(&seed);
            assert_eq!(ek.to_vec(), unhex(&k["ek"]), "ek from seed {}", &k["seed"].as_str().unwrap()[..12]);
            assert_eq!(dk.to_vec(), unhex(&k["dk"]), "dk from seed {}", &k["seed"].as_str().unwrap()[..12]);
            let encapsulations = k["encapsulations"].as_array().unwrap();
            for e in encapsulations {
                let (ct, ss) = encaps(&ek, &array(&e["m"])).expect("Go's key is taken");
                assert_eq!(ct.to_vec(), unhex(&e["c"]));
                assert_eq!(ss.to_vec(), unhex(&e["k"]));
                assert_eq!(decaps(&dk, &array(&e["c"])).unwrap().to_vec(), unhex(&e["k"]));
            }
            for t in k["tampered"].as_array().unwrap() {
                let c: [u8; CIPHERTEXT_BYTES] = array(&t["c"]);
                let got = decaps(&dk, &c).unwrap();
                assert_eq!(got.to_vec(), unhex(&t["k"]), "{}", t["changed"]);
                assert_eq!(got, rejection(&seed[32..], &c), "J(z || c)");
                assert!(encapsulations.iter().all(|e| unhex(&e["k"]) != got.to_vec()));
            }
        }
    }

    #[test]
    fn the_edge_key_is_taken_and_every_refused_key_is_refused() {
        let file = vectors();
        let edge = &file["edge_encapsulation"];
        let (ct, ss) = encaps(&array(&edge["ek"]), &array(&edge["m"])).expect("every coefficient q - 1 is taken");
        assert_eq!(ct.to_vec(), unhex(&edge["c"]));
        assert_eq!(ss.to_vec(), unhex(&edge["k"]));
        let refused = file["refused_encapsulation_keys"].as_array().unwrap();
        assert_eq!(refused.len(), 5);
        let mut of_length = 0;
        for r in refused {
            let ek = unhex(&r["ek"]);
            // A byte short or long can't reach `encapsulate` (its key is a fixed size); the C interface takes 1184 bytes.
            let Ok(ek) = <[u8; ENCAPSULATION_KEY_BYTES]>::try_from(ek.as_slice()) else { continue };
            of_length += 1;
            assert_eq!(encaps(&ek, &[7u8; 32]), Err(BadKey), "{}", r["why"]);
        }
        assert_eq!(of_length, 3);
    }

    #[test]
    fn gos_accumulated_test() {
        let file = vectors();
        let rounds = file["accumulated"]["n"].as_u64().unwrap();
        // As src/crypto/mlkem/mlkem_test.go's TestAccumulated: seeds, messages and random ciphertexts read in turn from
        // one SHAKE128 of nothing; everything made written into another, whose first 32 bytes are the sum.
        let mut s = Shake128::default().finalize_xof();
        let mut o = Shake128::default();
        for _ in 0..rounds {
            let mut seed = [0u8; SEED_BYTES];
            s.read(&mut seed);
            let (ek, dk) = keys_from(&seed);
            o.update(&ek);
            let mut m = [0u8; MESSAGE_BYTES];
            s.read(&mut m);
            let (ct, ss) = encaps(&ek, &m).unwrap();
            o.update(&ct);
            o.update(&ss);
            assert_eq!(decaps(&dk, &ct).unwrap(), ss);
            let mut random = [0u8; CIPHERTEXT_BYTES];
            s.read(&mut random);
            o.update(&decaps(&dk, &random).unwrap());
        }
        let mut sum = [0u8; 32];
        o.finalize_xof().read(&mut sum);
        assert_eq!(sum.to_vec(), unhex(&file["accumulated"]["shake128"]));
    }

    #[test]
    fn coefficients_of_q_or_more_are_refused_and_q_minus_one_is_taken() {
        let (ek, _) = keys_from(&[3u8; SEED_BYTES]);
        // Coefficient `index` (0 to 767) of t̂ set to `value`: two 12-bit values to three bytes, the even one low.
        let with = |index: usize, value: u32| {
            let mut b = ek;
            let at = index / 2 * 3;
            let mut x = b[at] as u32 | (b[at + 1] as u32) << 8 | (b[at + 2] as u32) << 16;
            x = if index % 2 == 0 { (x & !0xfff) | value } else { (x & !(0xfff << 12)) | value << 12 };
            b[at..at + 3].copy_from_slice(&x.to_le_bytes()[..3]);
            b
        };
        for index in [0, 1, 255, 256, 511, 512, 766, 767] {
            for value in [3329, 3330, 4095] {
                assert_eq!(encaps(&with(index, value), &[1u8; 32]), Err(BadKey), "coefficient {index} = {value}");
            }
            assert!(encaps(&with(index, 3328), &[1u8; 32]).is_ok(), "coefficient {index} = 3328");
        }
        let mut rho = ek;
        rho[1152..].fill(0xff);
        assert!(encaps(&rho, &[1u8; 32]).is_ok(), "ρ is any 32 bytes");
    }

    #[test]
    fn a_decapsulation_key_whose_hash_is_not_its_keys_is_refused() {
        let seed = [5u8; SEED_BYTES];
        let (ek, dk) = keys_from(&seed);
        let (ct, ss) = encaps(&ek, &[9u8; 32]).unwrap();
        for at in [1152, 2000, 2335, 2336, 2367] {
            let mut bad = dk;
            bad[at] ^= 1;
            let mut out = [0xaau8; 32];
            assert_eq!(decapsulate(&bad, &ct, &mut out), Err(BadKey), "byte {at}");
            assert_eq!(out, [0xaau8; 32], "nothing written for a key turned away");
        }
        // ŝ and z are outside the check: a changed ŝ gives a rejection value, a changed z the secret (z only rejects).
        for at in [0, 1151, 2368, 2399] {
            let mut changed = dk;
            changed[at] ^= 1;
            let got = decaps(&changed, &ct).unwrap();
            if at < 1152 {
                assert_ne!(got, ss, "byte {at}");
                assert_eq!(got, rejection(&seed[32..], &ct), "byte {at}");
            } else {
                assert_eq!(got, ss, "byte {at}");
            }
        }
    }

    /// What each takes on this machine, through the C functions as the Dart side calls them:
    /// `cargo test --release mlkem::tests::timings -- --ignored --nocapture`.
    #[test]
    #[ignore]
    fn timings() {
        let rounds = 2000u32;
        let time = |what: &str, mut work: Box<dyn FnMut()>| {
            for _ in 0..rounds / 10 {
                work();
            }
            let start = std::time::Instant::now();
            for _ in 0..rounds {
                work();
            }
            println!("ML-KEM-768 {what}: {:.1} µs", start.elapsed().as_secs_f64() * 1e6 / f64::from(rounds));
        };
        let seed = [0x5au8; SEED_BYTES];
        let (ek, dk) = keys_from(&seed);
        let (ct, _) = encaps(&ek, &[1u8; 32]).unwrap();
        time(
            "key pair",
            Box::new(move || {
                let (mut e, mut d) = ([0u8; ENCAPSULATION_KEY_BYTES], [0u8; DECAPSULATION_KEY_BYTES]);
                assert_eq!(unsafe { ghost_mlkem768_keypair(seed.as_ptr(), e.as_mut_ptr(), d.as_mut_ptr()) }, OK);
            }),
        );
        time(
            "encapsulate",
            Box::new(move || {
                let (mut c, mut k) = ([0u8; CIPHERTEXT_BYTES], [0u8; SHARED_SECRET_BYTES]);
                assert_eq!(unsafe { ghost_mlkem768_encaps(ek.as_ptr(), [2u8; 32].as_ptr(), c.as_mut_ptr(), k.as_mut_ptr()) }, OK);
            }),
        );
        time(
            "decapsulate",
            Box::new(move || {
                let mut k = [0u8; SHARED_SECRET_BYTES];
                assert_eq!(unsafe { ghost_mlkem768_decaps(dk.as_ptr(), ct.as_ptr(), k.as_mut_ptr()) }, OK);
            }),
        );
    }

    /// The three C functions as the Dart side calls them: the same bytes as the Rust ones, what is wrong answered
    /// (a null pointer, a key turned away), and buffers that overlap read before they are written.
    #[test]
    fn the_c_functions() {
        let seed = [0x42u8; SEED_BYTES];
        let (ek, dk) = keys_from(&seed);
        let (mut cek, mut cdk) = ([0u8; ENCAPSULATION_KEY_BYTES], [0u8; DECAPSULATION_KEY_BYTES]);
        assert_eq!(unsafe { ghost_mlkem768_keypair(seed.as_ptr(), cek.as_mut_ptr(), cdk.as_mut_ptr()) }, OK);
        assert_eq!((cek, cdk), (ek, dk));

        let m = [0x17u8; MESSAGE_BYTES];
        let (ct, ss) = encaps(&ek, &m).unwrap();
        let (mut cct, mut css) = ([0u8; CIPHERTEXT_BYTES], [0u8; SHARED_SECRET_BYTES]);
        assert_eq!(unsafe { ghost_mlkem768_encaps(ek.as_ptr(), m.as_ptr(), cct.as_mut_ptr(), css.as_mut_ptr()) }, OK);
        assert_eq!((cct, css), (ct, ss));
        let mut dss = [0u8; SHARED_SECRET_BYTES];
        assert_eq!(unsafe { ghost_mlkem768_decaps(dk.as_ptr(), ct.as_ptr(), dss.as_mut_ptr()) }, OK);
        assert_eq!(dss, ss);

        // A key turned away: BAD_KEY, and zeros where the answer would have gone.
        let mut bad = ek;
        bad[0] = 0xff;
        bad[1] |= 0x0f;
        let (mut bct, mut bss) = ([1u8; CIPHERTEXT_BYTES], [1u8; SHARED_SECRET_BYTES]);
        assert_eq!(unsafe { ghost_mlkem768_encaps(bad.as_ptr(), m.as_ptr(), bct.as_mut_ptr(), bss.as_mut_ptr()) }, BAD_KEY);
        assert_eq!((bct, bss), ([0u8; CIPHERTEXT_BYTES], [0u8; SHARED_SECRET_BYTES]));
        let mut bdk = dk;
        bdk[2340] ^= 0x80;
        let mut out = [1u8; SHARED_SECRET_BYTES];
        assert_eq!(unsafe { ghost_mlkem768_decaps(bdk.as_ptr(), ct.as_ptr(), out.as_mut_ptr()) }, BAD_KEY);
        assert_eq!(out, [0u8; SHARED_SECRET_BYTES]);

        // Null pointers, each in turn.
        let null = std::ptr::null::<u8>();
        let null_mut = std::ptr::null_mut::<u8>();
        unsafe {
            assert_eq!(ghost_mlkem768_keypair(null, cek.as_mut_ptr(), cdk.as_mut_ptr()), MALFORMED);
            assert_eq!(ghost_mlkem768_keypair(seed.as_ptr(), null_mut, cdk.as_mut_ptr()), MALFORMED);
            assert_eq!(ghost_mlkem768_keypair(seed.as_ptr(), cek.as_mut_ptr(), null_mut), MALFORMED);
            assert_eq!(ghost_mlkem768_encaps(null, m.as_ptr(), cct.as_mut_ptr(), css.as_mut_ptr()), MALFORMED);
            assert_eq!(ghost_mlkem768_encaps(ek.as_ptr(), null, cct.as_mut_ptr(), css.as_mut_ptr()), MALFORMED);
            assert_eq!(ghost_mlkem768_encaps(ek.as_ptr(), m.as_ptr(), null_mut, css.as_mut_ptr()), MALFORMED);
            assert_eq!(ghost_mlkem768_encaps(ek.as_ptr(), m.as_ptr(), cct.as_mut_ptr(), null_mut), MALFORMED);
            assert_eq!(ghost_mlkem768_decaps(null, ct.as_ptr(), dss.as_mut_ptr()), MALFORMED);
            assert_eq!(ghost_mlkem768_decaps(dk.as_ptr(), null, dss.as_mut_ptr()), MALFORMED);
            assert_eq!(ghost_mlkem768_decaps(dk.as_ptr(), ct.as_ptr(), null_mut), MALFORMED);
        }

        // One buffer for the input and the answer: the input is read whole before anything is written.
        let mut shared = [0u8; DECAPSULATION_KEY_BYTES];
        shared.copy_from_slice(&dk);
        let p = shared.as_mut_ptr();
        assert_eq!(unsafe { ghost_mlkem768_decaps(p, ct.as_ptr(), p) }, OK);
        assert_eq!(shared[..32], ss);
        let mut room = [0u8; CIPHERTEXT_BYTES + 64];
        room[..32].copy_from_slice(&m);
        let p = room.as_mut_ptr();
        let mut ek_at = [0u8; ENCAPSULATION_KEY_BYTES];
        ek_at.copy_from_slice(&ek);
        assert_eq!(unsafe { ghost_mlkem768_encaps(ek_at.as_ptr(), p, p, p.wrapping_add(CIPHERTEXT_BYTES)) }, OK);
        assert_eq!(room[..CIPHERTEXT_BYTES], ct);
        assert_eq!(room[CIPHERTEXT_BYTES..CIPHERTEXT_BYTES + 32], ss);
    }
}
