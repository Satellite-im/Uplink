#!/usr/bin/env node
// The extension built into dist/chrome (or dist/firefox), ready to load unpacked:
//
//   node build.mjs                       chrome, for the live hub (wss://satellite.im/hub)
//   node build.mjs chrome --hub=wss://127.0.0.1:8787/hub --out=.verify/ext   a local relay, for tests
//
// The hub is fixed at build time (`__GHOST_HUB__`, which ghost/relay.ts reads). Only wss, or a relay on this
// computer, is accepted. Another hub is named on the command line and nowhere else: an environment variable left set
// in a shell would otherwise build a release that sends every sign-in to another host (audit 2026-12-11, L8). A build
// for any hub but the live one goes to a folder that has to be named too, so it is never mistaken for dist/.
import { build } from 'esbuild';
import { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { existsSync } from 'node:fs';
import { manifest, RELEASE_HUB } from './src/manifest.ts';

const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const option = (name) => args.find((a) => a.startsWith(`--${name}=`))?.slice(name.length + 3);
const targets = args.filter((a) => !a.startsWith('--'));
const hub = (option('hub') ?? RELEASE_HUB).replace(/\/+$/, '');
if (process.env.GHOST_HUB) console.warn('build: GHOST_HUB in the environment is ignored; name another hub with --hub=');
if (hub !== RELEASE_HUB && !option('out')) {
  console.error(`build: ${hub} is not the live hub; give such a build its own folder with --out=`);
  process.exit(2);
}
const out = option('out') ?? join(here, 'dist');

const where = new URL(hub);
if (!(where.protocol === 'wss:' || (where.protocol === 'ws:' && ['127.0.0.1', 'localhost'].includes(where.hostname)))) {
  console.error(`build: the hub must be wss, or on this computer; ${hub} is neither.`);
  process.exit(2);
}

const { version } = JSON.parse(readFileSync(join(here, 'package.json'), 'utf8'));

for (const target of targets.length ? targets : ['chrome']) {
  if (target !== 'chrome' && target !== 'firefox') {
    console.error(`build: no such browser "${target}"`);
    process.exit(2);
  }
  const dir = join(out, target);
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });
  await build({
    entryPoints: { background: 'src/background.ts', popup: 'src/popup/popup.tsx' },
    absWorkingDir: here,
    outdir: dir,
    bundle: true,
    format: 'iife',
    target: target === 'chrome' ? 'chrome120' : 'firefox128',
    minify: false, // readable, so a store reviewer reads what runs
    legalComments: 'inline',
    define: { __GHOST_HUB__: JSON.stringify(hub), 'process.env.NODE_ENV': '"production"' },
    jsx: 'automatic',
    logLevel: 'warning',
  });
  writeFileSync(join(dir, 'popup.html'), readFileSync(join(here, 'src/popup/popup.html')));
  writeFileSync(join(dir, 'popup.css'), readFileSync(join(here, 'src/popup/popup.css')));
  // The Glacier kit, as the app draws with it (vendor/@glacier: the tokens, and the components' compiled styles, whose
  // class names match the JS bundled into popup.js). 
  writeFileSync(join(dir, 'tokens.css'), readFileSync(join(here, 'vendor/@glacier/tokens/tokens.css')));
  writeFileSync(join(dir, 'glacier.css'), readFileSync(join(here, 'vendor/@glacier/react/dist/styles.css')));
  // The app's own ink palette over the kit's tokens (a copy of the app's assets/css/ink.css, kept here so the
  // repository builds on its own):
  // paper and ink, so the popup is the app's colours, not the kit's default blue.
  writeFileSync(join(dir, 'ink.css'), readFileSync(join(here, 'src/popup/ink.css')));
  if (existsSync(join(here, 'icons'))) cpSync(join(here, 'icons'), join(dir, 'icons'), { recursive: true });
  writeFileSync(join(dir, 'manifest.json'), `${JSON.stringify(manifest(target, { version }), null, 2)}\n`);
  console.log(`build: ${dir} (${target}, ${hub}${hub === RELEASE_HUB ? '' : ', NOT the live hub'})`);
}
