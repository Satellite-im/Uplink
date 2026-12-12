#!/usr/bin/env node
/**
 * Puts the SDK's drop-in chat (uplink-sdk's web/) into the site, from a build of it:
 *
 *   node tool/sdk-chat.mjs <uplink-sdk>/web/dist     then node tool/build-docs.mjs
 *
 * - site/sdk/uplink-chat-<version>-<hash>.js is the one a site's page names, with the file's hash beside it. Named for
 *   what is in it, so it never changes. ONE THAT HAS BEEN LIVE IS NEVER TAKEN AWAY: the site's folder is swapped whole as
 *   it ships, and every page that names it would lose its chat. So the older ones stay here, and none is written over.
 * - site/sdk/uplink-chat.js is the same file under the name that moves on.
 * - The two lines the docs give (docs-src/pages/sdk/web.html) name the new file and its hash.
 *
 * A page elsewhere that names the hash needs the header tool/deploy-sdk-route.mjs has the box send.
 */
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const SDK = join(ROOT, 'site', 'sdk');
const DOC = join(ROOT, 'docs-src', 'pages', 'sdk', 'web.html');
const fail = (message) => {
  console.error(`x ${message}`);
  process.exit(1);
};

const dist = process.argv[2];
if (!dist) fail('It takes the build: node tool/sdk-chat.mjs <uplink-sdk>/web/dist');
const said = JSON.parse(readFileSync(join(dist, 'integrity.json'), 'utf8'));
if (!/^uplink-chat-[0-9A-Za-z.-]+-[0-9a-f]{12}\.js$/.test(said.file)) fail(`integrity.json names ${said.file}, which is no pinned file.`);
const script = readFileSync(join(dist, said.file));
if (`sha384-${createHash('sha384').update(script).digest('base64')}` !== said.integrity) fail(`${said.file} is not what integrity.json says it is: build it again.`);
if (!script.equals(readFileSync(join(dist, 'uplink-chat.js')))) fail('uplink-chat.js and the pinned file differ: build them again.');
const pinned = join(SDK, said.file);
if (existsSync(pinned) && !script.equals(readFileSync(pinned))) fail(`site/sdk/${said.file} is here with other contents, and is never written over.`);

const doc = readFileSync(DOC, 'utf8');
const line = /&lt;script src="https:\/\/satellite\.im\/sdk\/uplink-chat[^"]*"[^\n]*?&gt;&lt;\/script&gt;/g;
if ((doc.match(line) ?? []).length !== 1) fail(`${DOC} should have the script's line once.`);
writeFileSync(pinned, script);
writeFileSync(join(SDK, 'uplink-chat.js'), script);
writeFileSync(DOC, doc.replace(line, () => `&lt;script src="https://satellite.im/sdk/${said.file}" integrity="${said.integrity}" crossorigin="anonymous" defer&gt;&lt;/script&gt;`));
console.log(`ok site/sdk/${said.file}, site/sdk/uplink-chat.js and the docs' line. Now: node tool/build-docs.mjs`);
