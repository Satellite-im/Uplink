#!/usr/bin/env node
/**
 * Lets the release and deploy scripts log in to the box with a key, so its lockout on password logins never stops a
 * release (Matt, 2026-11-28: "We shouldn't have to worry about lockouts"; tool/lib/box.mjs).
 *
 *   node tool/box-key.mjs           make ~/.config/uplink/box_ed25519 where there is none, and add its public half to the
 *                                   box's ~/.ssh/authorized_keys (one password login); then check the key logs in
 *   node tool/box-key.mjs --print   say what it would do, and change nothing
 *
 * The key is this Mac's alone: made here, never sent anywhere but its public half, kept with the box's login (chmod
 * 600). Its line in authorized_keys is marked `uplink-release <this Mac's name>`, so it can be found and taken out.
 * Adding it twice adds it once. To take it away: delete that line on the box, and the file here.
 */
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { hostname } from 'node:os';
import { BOX_KEY, boxSshOptions, loadEnv, openBox } from './lib/box.mjs';

const printOnly = process.argv.includes('--print');
const env = loadEnv();
const label = `uplink-release ${hostname().replace(/[^A-Za-z0-9._-]/g, '-')}`;

if (!existsSync(BOX_KEY)) {
  if (printOnly) console.log(`would make ${BOX_KEY} (ed25519, no passphrase), marked "${label}"`);
  else {
    const made = spawnSync('ssh-keygen', ['-t', 'ed25519', '-N', '', '-C', label, '-f', BOX_KEY, '-q'], { stdio: 'inherit' });
    if (made.status !== 0) process.exit(1);
    console.log(`ok made ${BOX_KEY}`);
  }
} else console.log(`ok ${BOX_KEY} is there`);

if (printOnly) {
  console.log(`would add ${BOX_KEY}.pub to ${env.UPLINK_DEPLOY_USER}@${env.UPLINK_DEPLOY_HOST}:~/.ssh/authorized_keys, once, with one password login`);
  process.exit(0);
}

const pub = readFileSync(`${BOX_KEY}.pub`, 'utf8').trim();
if (!/^ssh-ed25519 [A-Za-z0-9+/=]+ [^\n]+$/.test(pub)) {
  console.error(`x ${BOX_KEY}.pub isn't an ed25519 public key`);
  process.exit(1);
}
// A connection of its own, opened with the password, and the key's line added where it isn't already.
const box = openBox(env, boxSshOptions());
const add = box.exec(`set -e; umask 077; mkdir -p ~/.ssh; touch ~/.ssh/authorized_keys; grep -qxF '${pub}' ~/.ssh/authorized_keys || echo '${pub}' >> ~/.ssh/authorized_keys; echo ok`, { stdio: ['ignore', 'pipe', 'inherit'] });
box.close();
if (add.status !== 0 || !String(add.stdout).includes('ok')) {
  console.error(`x the key couldn't be added (ssh ended with ${add.status}): if the box refused the password, it is the lockout; try again later`);
  process.exit(1);
}
console.log(`ok the key is in ${env.UPLINK_DEPLOY_USER}@${env.UPLINK_DEPLOY_HOST}:~/.ssh/authorized_keys`);
// And it logs in alone, with no password and no shared connection to ride.
const check = spawnSync('ssh', ['-p', env.UPLINK_DEPLOY_PORT || '22', '-i', BOX_KEY, '-o', 'IdentitiesOnly=yes', '-o', 'BatchMode=yes', '-o', 'PreferredAuthentications=publickey', '-o', 'ControlPath=none', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=20', `${env.UPLINK_DEPLOY_USER}@${env.UPLINK_DEPLOY_HOST}`, 'true'], { stdio: 'inherit' });
console.log(check.status === 0 ? 'ok the key logs in by itself: releases no longer spend password logins' : `x the key didn't log in by itself (ssh ended with ${check.status}): the box may not take keys for this account`);
process.exit(check.status === 0 ? 0 : 1);
