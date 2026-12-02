#!/usr/bin/env node
/**
 * The release key Windows and Linux updates are signed with (tool/lib/update_sign.mjs; lib/desktop/updates.dart,
 * UpdateSignature): made once, on the Mac the releases are published from.
 *
 *   node tool/update-key.mjs          makes the key where there is none, and lists its public half in the app
 *   node tool/update-key.mjs --show   says the key's public half and whether the app lists it; changes nothing
 *
 * The private half goes to ~/.config/uplink/update-signing-key.pem, readable by this account only, and is never
 * overwritten: a key that is here is listed, not replaced. Its public half is added to lib/desktop/update_keys.dart,
 * which has to be committed and released for any copy to believe it.
 *
 * Keep a copy of the .pem somewhere safe (a password manager): without it no Windows or Linux copy that holds its
 * public half will update itself again until it is installed by hand. To replace the key, list the new one beside the
 * old in update_keys.dart, release, and only then take the old one out.
 */
import { createPrivateKey, createPublicKey, generateKeyPairSync } from 'node:crypto';
import { chmodSync, existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { KEYS_DART, KEY_PATH, compressedHex, listedKeys } from './lib/update_sign.mjs';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const show = process.argv.includes('--show');

let made = false;
if (!existsSync(KEY_PATH)) {
  if (show) {
    console.log(`No release key at ${KEY_PATH}.`);
    process.exit(1);
  }
  mkdirSync(dirname(KEY_PATH), { recursive: true, mode: 0o700 });
  const { privateKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  // 'wx': never over a key that appeared meanwhile.
  writeFileSync(KEY_PATH, privateKey.export({ type: 'pkcs8', format: 'pem' }), { mode: 0o600, flag: 'wx' });
  made = true;
}
if ((statSync(KEY_PATH).mode & 0o077) !== 0) {
  if (show) console.log(`${KEY_PATH} can be read by other accounts on this Mac.`);
  else chmodSync(KEY_PATH, 0o600);
}
const mine = compressedHex(createPublicKey(createPrivateKey(readFileSync(KEY_PATH))));
const listed = listedKeys(ROOT);
console.log(`${made ? 'Made' : 'The'} release key: ${KEY_PATH}`);
console.log(`  public half ${mine}`);
if (listed.includes(mine)) {
  console.log(`  listed in ${KEYS_DART}`);
} else if (show) {
  console.log(`  not listed in ${KEYS_DART}`);
  process.exit(1);
} else {
  const file = join(ROOT, KEYS_DART);
  const text = readFileSync(file, 'utf8');
  const keys = [...listed, mine];
  const list = `const updateKeys = <String>[\n${keys.map((k) => `  '${k}',\n`).join('')}];\n`;
  const next = text.replace(/const updateKeys = <String>\[[^\]]*\];\n/, list);
  if (next === text) {
    console.error(`x ${KEYS_DART} has no updateKeys list to add it to.`);
    process.exit(1);
  }
  writeFileSync(file, next);
  console.log(`  added to ${KEYS_DART}: commit it, and the next release carries it`);
}
if (made) console.log('Keep a copy of the .pem somewhere safe: without it, Windows and Linux copies stop updating themselves.');
