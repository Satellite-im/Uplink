/**
 * The release key that Windows and Linux updates are signed with (lib/desktop/updates.dart, UpdateSignature; the
 * Stage 1 security baseline, 2026-12-01: "the client trusts a co-hosted artifact and hash").
 *
 * The private half is this Mac's alone, at ~/.config/uplink/update-signing-key.pem (made by `node tool/update-key.mjs`,
 * readable by this account only), and never goes to a runner or the box: tool/release-windows.mjs and
 * tool/release-linux.mjs sign windows.json and linux.json here, after the build is downloaded and before anything is
 * uploaded. The public half is listed in lib/desktop/update_keys.dart, which is what the app believes.
 *
 * A signature is P-256 ECDSA over SHA-256, r then s (64 bytes, hex), as the app's NetCrypto.verify reads it; a public
 * key is 33 bytes compressed, hex.
 */
import { createPrivateKey, createPublicKey, sign, verify } from 'node:crypto';
import { existsSync, readFileSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

export const KEY_PATH = join(homedir(), '.config/uplink/update-signing-key.pem');
export const KEYS_DART = 'lib/desktop/update_keys.dart';

/** Which file of a release a signature is on (UpdateSignature.windows, .linuxDeb, .linuxTar). */
export const WINDOWS = 'windows';
export const LINUX_DEB = 'linux-deb';
export const LINUX_TAR = 'linux-tar';

/** The bytes signed for a file [what] of a release: UpdateSignature.statement's, line for line. */
export function statement(what, { version, versionCode, sha256, bytes }) {
  return Buffer.from(`uplink-update v1\n${what}\n${version}\n${versionCode}\n${String(sha256).toLowerCase()}\n${bytes}\n`, 'utf8');
}

/** A public key as the app lists it: 33 bytes compressed, hex. */
export function compressedHex(publicKey) {
  const jwk = publicKey.export({ format: 'jwk' });
  const x = Buffer.from(jwk.x, 'base64url');
  const y = Buffer.from(jwk.y, 'base64url');
  return Buffer.concat([Buffer.from([2 + (y[y.length - 1] & 1)]), x]).toString('hex');
}

/** The keys lib/desktop/update_keys.dart lists, as hex. */
export function listedKeys(root) {
  const text = readFileSync(join(root, KEYS_DART), 'utf8');
  return [...text.matchAll(/'((?:02|03)[0-9a-f]{64})'/g)].map((m) => m[1]);
}

/** [info] signed as the file [what] with [privateKey]: the signature, hex. */
export function signWith(privateKey, what, info) {
  return sign('sha256', statement(what, info), { key: privateKey, dsaEncoding: 'ieee-p1363' }).toString('hex');
}

/** Whether [sigHex] is [publicKey]'s on [info] as the file [what]. */
export function verifyWith(publicKey, what, info, sigHex) {
  return verify('sha256', statement(what, info), { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(sigHex, 'hex'));
}

/**
 * The release key, checked before a release starts: it is here, kept from everyone else, and one the app lists (an
 * update signed with a key the app doesn't hold would leave every copy saying to download it by hand). Returns what
 * signs a file of the release; stops the release through [fail] otherwise.
 */
export function updateSigner(root, fail) {
  if (!existsSync(KEY_PATH)) fail(`No release key at ${KEY_PATH}: Windows and Linux updates are signed with it. Make it once with node tool/update-key.mjs.`);
  if ((statSync(KEY_PATH).mode & 0o077) !== 0) fail(`${KEY_PATH} can be read by other accounts on this Mac: chmod 600 it.`);
  const privateKey = createPrivateKey(readFileSync(KEY_PATH));
  const publicKey = createPublicKey(privateKey);
  const mine = compressedHex(publicKey);
  if (!listedKeys(root).includes(mine)) fail(`The release key (${mine}) is not in ${KEYS_DART}, so the app would not believe what it signs. Run node tool/update-key.mjs to list it: the release must carry it.`);
  return {
    publicHex: mine,
    sign(what, info) {
      const sig = signWith(privateKey, what, info);
      if (!verifyWith(publicKey, what, info, sig)) fail(`The signature on ${what} did not check out.`);
      return sig;
    },
  };
}
