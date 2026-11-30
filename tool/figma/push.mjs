// What goes to the Figma file besides the screens, and the uploads themselves (see tool/figma/README.md).
//
//   node tool/figma/push.mjs code                      build/figma/code.svg: rebuild.js, stored in the file
//   node tool/figma/push.mjs vars  build/figma/phone   build/figma/vars.svg: the token variables
//   node tool/figma/push.mjs icons build/figma/phone   build/figma/icons.svg: every icon the screens use
//   node tool/figma/push.mjs upload <file> <url> [<file> <url> ...]
//                                                      posts each file to its upload URL (from upload_assets),
//                                                      prints {file: placed node id}
import fs from 'node:fs';
import path from 'node:path';
import { varName } from './shared.mjs';

const [cmd, ...rest] = process.argv.slice(2);
const here = path.dirname(new URL(import.meta.url).pathname);
const out = 'build/figma';

function carrier(payload, ascii) {
  const text = ascii ?? JSON.stringify(payload);
  const b64 = Buffer.from(text, 'utf8').toString('base64');
  const chunks = b64.match(/.{1,4000}/g) ?? [];
  return [
    '<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100">',
    ...chunks.map((c, i) => `<text id="spec:${String(i).padStart(4, '0')}" x="0" y="${10 + i}" font-family="Inter" font-size="1">${c}</text>`),
    '</svg>',
  ].join('\n');
}

if (cmd === 'code') {
  const src = fs.readFileSync(path.join(here, 'rebuild.js'), 'utf8');
  if (/[^\x00-\x7f]/.test(src)) throw new Error('rebuild.js must be ASCII');
  fs.mkdirSync(out, { recursive: true });
  fs.writeFileSync(path.join(out, 'code.svg'), carrier(null, src));
  console.log(`code.svg: ${src.length} chars`);
} else if (cmd === 'vars') {
  const tokens = JSON.parse(fs.readFileSync(path.join(rest[0], 'tokens.json'), 'utf8'));
  const colors = {};
  for (const [token, light] of Object.entries(tokens.light.colors)) {
    const dark = tokens.dark.colors[token] ?? light;
    colors[varName(token)] = { light, dark, css: token };
  }
  const lengths = {};
  for (const [token, v] of Object.entries(tokens.light.lengths)) {
    let m;
    if ((m = token.match(/^glacier-space-(\w+)$/))) lengths[`Space/${m[1]}`] = { v, scopes: ['GAP', 'WIDTH_HEIGHT'], css: token };
    else if ((m = token.match(/^glacier-radius-(\w+)$/)) && m[1] !== 'scale') lengths[`Radius/${m[1]}`] = { v: Math.min(v, 9999), scopes: ['CORNER_RADIUS'], css: token };
  }
  fs.writeFileSync(path.join(out, 'vars.svg'), carrier({ kind: 'vars', colors, lengths }));
  console.log(`vars.svg: ${Object.keys(colors).length} colours, ${Object.keys(lengths).length} lengths`);
} else if (cmd === 'icons') {
  const icons = JSON.parse(fs.readFileSync(path.join(rest[0], 'icons.json'), 'utf8'));
  fs.writeFileSync(path.join(out, 'icons.svg'), carrier({ kind: 'icons', icons }));
  console.log(`icons.svg: ${Object.keys(icons).length} icons`);
} else if (cmd === 'upload') {
  const pairs = [];
  for (let i = 0; i < rest.length; i += 2) pairs.push([rest[i], rest[i + 1]]);
  const results = await Promise.all(
    pairs.map(async ([file, url]) => {
      const form = new FormData();
      form.append('file', new Blob([fs.readFileSync(file)], { type: 'image/svg+xml' }), path.basename(file));
      const res = await fetch(url, { method: 'POST', body: form });
      const body = await res.json().catch(() => ({}));
      return [path.basename(file, '.svg'), body.placedOnNodeId ?? `error ${res.status} ${JSON.stringify(body).slice(0, 200)}`];
    }),
  );
  console.log(JSON.stringify(Object.fromEntries(results)));
} else {
  throw new Error('usage: push.mjs code | vars <dir> | icons <dir> | upload <file> <url> ...');
}
