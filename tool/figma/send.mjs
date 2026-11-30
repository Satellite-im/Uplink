// Posts files to upload URLs given by their ids alone (the part of each upload_assets URL that differs), in order:
//   node tool/figma/send.mjs <pageId> <file|bundles.json> ... -- <uuid> ...
// prints {name: placed node id}.
import fs from 'node:fs';
import path from 'node:path';

const args = process.argv.slice(2);
const page = args.shift();
const cut = args.indexOf('--');
const sources = args.slice(0, cut), ids = args.slice(cut + 1);
const files = sources.flatMap((s) => (s.endsWith('.json') ? JSON.parse(fs.readFileSync(s, 'utf8')).map((b) => b.file) : [s]));
if (files.length !== ids.length) throw new Error(`${files.length} files, ${ids.length} urls`);
// Eight at a time, once each: a second post to the same URL is refused, so one that answered badly is looked up by
// its name on the page instead (rebuild.js, importedIds).
const results = new Array(files.length);
let next = 0;
async function worker() {
  while (next < files.length) {
    const i = next++;
    const file = files[i];
    const url = `https://mcp.figma.com/mcp/upload/${ids[i]}/submit?scaleMode=FILL&currentPageId=${encodeURIComponent(page)}`;
    const form = new FormData();
    form.append('file', new Blob([fs.readFileSync(file)], { type: 'image/svg+xml' }), path.basename(file));
    try {
      const res = await fetch(url, { method: 'POST', body: form, signal: AbortSignal.timeout(300000) });
      const body = await res.json().catch(() => ({}));
      results[i] = [file, body.placedOnNodeId ?? `error ${res.status} ${JSON.stringify(body).slice(0, 160)}`];
    } catch (e) {
      results[i] = [file, `error ${e.message}`];
    }
  }
}
await Promise.all(Array.from({ length: 8 }, worker));
const out = Object.fromEntries(results);
fs.writeFileSync('build/figma/last-upload.json', JSON.stringify(out, null, 1));
console.log(JSON.stringify(out));
