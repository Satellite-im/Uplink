#!/usr/bin/env node
/**
 * The relay as a program people download and run (Matt, 2026-12-06: "ship a binary with the app people can download and
 * run which generates a config file with standard values that will connect it to our network"): relay/bin/relay.dart
 * compiled to one native program for each system, nothing else needed to run it. Its first start writes relay.env with
 * Uplink's standard settings (relay/lib/settings_file.dart), and `uplink-relay init --public relay.example.com` writes
 * it with the relay's own address; people then add the relay in the app by that address (Settings › Routes › Relay
 * server › Your relays).
 *
 *   node tool/build-relay.mjs [--no-notarize]
 *
 * Writes build/relay-download/: uplink-relay-<version>-macos-arm64.zip (signed with the Developer ID and notarised, as
 * the Mac app is: tool/release-mac.mjs), -linux-x64.tar.gz and -linux-arm64.tar.gz (cross-compiled here), each with a
 * README.txt, and SHA256SUMS. Windows can't be compiled from a Mac (Dart's cross-compiling reaches Linux alone): it is
 * built on a Windows runner by relay/.github/workflows/relay-binaries.yml. A Mac with an Intel chip runs the arm64
 * program through Rosetta.
 *
 * It only builds: nothing is put on the site or anywhere else.
 */
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync, chmodSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const RELAY = join(ROOT, 'relay');
const OUT = join(ROOT, 'build/relay-download');
const TEAM = 'F6ZAL7ANAD';
const IDENTITY = process.env.GHOST_MAC_IDENTITY ?? `Developer ID Application: Matt Wisniewski (${TEAM})`;
const args = process.argv.slice(2);
const notarize = !args.includes('--no-notarize');

const say = (s) => console.log(s);
const fail = (s) => {
  console.error(`build-relay: ${s}`);
  process.exit(1);
};
const run = (cmd, a, opts = {}) => {
  const r = spawnSync(cmd, a, { stdio: 'inherit', ...opts });
  if (r.status !== 0) fail(`${cmd} ${a.slice(0, 3).join(' ')} … failed`);
};

const version = /^version:\s*([0-9][^\s+]*)/m.exec(readFileSync(join(RELAY, 'pubspec.yaml'), 'utf8'))?.[1];
if (!version) fail('no version in relay/pubspec.yaml');
if (!existsSync(join(RELAY, 'bin/relay.dart'))) fail('relay/ is empty: run `git submodule update --init relay`');

const readme = (exe) => `Uplink relay ${version}

A relay Uplink's apps connect through, linked with Uplink's own relays so people on yours and on Uplink's reach each other.
It sees which installs talk and when, never what they say: messages are sealed end to end.

Start it:
  ${exe}

The first start writes relay.env beside it with Uplink's standard settings. To give it your relay's address (so people
can add it in Uplink, and Uplink's relays pass messages to it), write the file with:
  ${exe} init --public relay.example.com --force

It listens on 127.0.0.1:8787. Put a web server with a certificate in front of it, so apps reach it at wss://. With Caddy:
  relay.example.com {
    reverse_proxy 127.0.0.1:8787
  }

People add it in Uplink under Settings > Routes > Relay server > Your relays, by its address (relay.example.com).
Every setting: https://github.com/Satellite-im/uplink-relay/blob/main/deploy/relay.env.example
`;

function notaryCredentials() {
  let issuer = process.env.APPLE_API_ISSUER;
  let keyId = process.env.APPLE_API_KEY;
  let keyPath = process.env.APPLE_API_KEY_PATH;
  const shared = join(homedir(), '.config/mattssoftware/signing/asc-api.env');
  if (!(issuer && keyId && keyPath) && existsSync(shared)) {
    const kept = Object.fromEntries(
      readFileSync(shared, 'utf8')
        .split('\n')
        .map((line) => /^\s*(?:export\s+)?([A-Z_]+)\s*=\s*"?([^"\n]*?)"?\s*$/.exec(line))
        .filter(Boolean)
        .map((m) => [m[1], m[2]]),
    );
    issuer ||= kept.ASC_ISSUER_ID;
    keyId ||= kept.ASC_KEY_ID;
    keyPath ||= kept.ASC_KEY_PATH?.replace(/^\$\{?HOME\}?(?=\/)|^~(?=\/)/, homedir());
  }
  return issuer && keyId && keyPath && existsSync(keyPath) ? { issuer, keyId, keyPath } : null;
}

rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
run('dart', ['pub', 'get'], { cwd: RELAY, stdio: ['ignore', 'ignore', 'inherit'] });

const made = [];
for (const [os, arch] of [['macos', 'arm64'], ['linux', 'x64'], ['linux', 'arm64']]) {
  const name = `uplink-relay-${version}-${os}-${arch}`;
  const dir = join(OUT, name);
  mkdirSync(dir);
  const exe = join(dir, 'uplink-relay');
  say(`> ${name}`);
  run('dart', ['compile', 'exe', ...(os === 'linux' ? ['--target-os', 'linux', '--target-arch', arch] : []), 'bin/relay.dart', '-o', exe], { cwd: RELAY, stdio: ['ignore', 'ignore', 'inherit'] });
  chmodSync(exe, 0o755);
  writeFileSync(join(dir, 'README.txt'), readme('./uplink-relay'));
  if (os === 'macos') {
    // Developer ID, a secure timestamp and the hardened runtime, as notarisation asks of any program.
    run('codesign', ['--force', '--timestamp', '--options', 'runtime', '--sign', IDENTITY, exe], { stdio: ['ignore', 'ignore', 'inherit'] });
    const zip = join(OUT, `${name}.zip`);
    run('ditto', ['-c', '-k', '--keepParent', dir, zip]);
    if (notarize) {
      const n = notaryCredentials();
      if (!n) fail('no App Store Connect key for notarytool (APPLE_API_* or ~/.config/mattssoftware/signing/asc-api.env); --no-notarize builds it unnotarised');
      say('  notarising (a few minutes)');
      // A bare program can't have a ticket stapled to it: Gatekeeper asks Apple for it the first time it is run.
      run('xcrun', ['notarytool', 'submit', zip, '--key', n.keyPath, '--key-id', n.keyId, '--issuer', n.issuer, '--wait']);
    }
    made.push(zip);
  } else {
    const tgz = join(OUT, `${name}.tar.gz`);
    run('tar', ['-czf', tgz, '-C', OUT, name]);
    made.push(tgz);
  }
  rmSync(dir, { recursive: true });
}

const sums = made.map((f) => `${createHash('sha256').update(readFileSync(f)).digest('hex')}  ${f.slice(OUT.length + 1)}`).join('\n') + '\n';
writeFileSync(join(OUT, 'SHA256SUMS'), sums);
say(`ok ${made.length} builds in build/relay-download${notarize ? '' : ' (the Mac one not notarised)'}:\n${sums}Windows: relay/.github/workflows/relay-binaries.yml, on a Windows runner.`);
