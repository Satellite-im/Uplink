#!/usr/bin/env node
/**
 * Opens a web build in a browser, served by a relay on this machine (never Uplink's), and says what a first visit fetched.
 *
 *   node tool/ci/builds/open-web.mjs <build/web> [--page /app/] [--port 8787] [--out visit.json] [--shot page.png]
 *
 * It holds where: the app draws its first screen (Flutter's own event, and its view is on the page); the page logs no
 * error and throws none; no file of it is missing; and nothing is asked of any address but the relay's own. What two
 * people do with it once it is open is tool/web/e2e.mjs's. `bytes` in the --out file is everything the visit carried
 * over the network until ten seconds after the first screen, packed as it was sent: what someone waits for.
 *
 * Playwright is looked for where GHOST_PLAYWRIGHT names its index.mjs, as tool/web/e2e.mjs does.
 */
import { spawn } from 'node:child_process';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const args = process.argv.slice(2);
const option = (name, fallback) => {
  const at = args.indexOf(`--${name}`);
  return at >= 0 ? args[at + 1] : fallback;
};
const port = option('port', '8787');
const origin = `http://127.0.0.1:${port}`;
const page0 = option('page', '/app/');
const { chromium } = await import(pathToFileURL(process.env.GHOST_PLAYWRIGHT).href);

const kept = mkdtempSync(join(tmpdir(), 'relay-'));
const relay = spawn('dart', ['run', 'bin/relay.dart', '--port', port, '--web', resolve(args[0]), '--data', kept], { cwd: resolve('relay'), stdio: ['ignore', 'inherit', 'inherit'] });
const wrong = [];
let bytes = 0, files = 0;
try {
  let there = false;
  for (let i = 0; i < 90 && !there; i++) {
    await new Promise((r) => setTimeout(r, 1000));
    there = await fetch(`${origin}${page0}`).then((r) => r.ok, () => false);
  }
  if (!there) throw new Error(`the relay never served ${page0}`);

  const browser = await chromium.launch();
  const page = await (await browser.newContext({ viewport: { width: 1280, height: 800 } })).newPage();
  page.on('console', (m) => m.type() === 'error' && wrong.push(`the page logged: ${m.text()}`));
  page.on('pageerror', (e) => wrong.push(`the page threw: ${e.message}`));
  page.on('requestfailed', (r) => wrong.push(`not fetched: ${r.url()} (${r.failure()?.errorText})`));
  page.on('request', (r) => {
    const u = new URL(r.url());
    if (u.protocol.startsWith('http') && u.origin !== origin) wrong.push(`asked another address: ${u.origin}${u.pathname}`);
  });
  const counted = [];
  page.on('response', (r) => {
    if (r.status() >= 400) wrong.push(`${r.status()} for ${r.url()}`);
  });
  page.on('requestfinished', (r) => counted.push(r.sizes().then((s) => { bytes += s.responseBodySize + s.responseHeadersSize; files++; }, () => {})));
  await page.addInitScript(() => window.addEventListener('flutter-first-frame', () => { window.drewFirst = performance.now(); }));
  await page.goto(`${origin}${page0}`);
  await page.waitForFunction(() => window.drewFirst && document.querySelector('flutter-view, flt-glass-pane'), null, { timeout: 120000 });
  console.log(`first screen after ${Math.round(await page.evaluate(() => window.drewFirst))} ms here`);
  await page.waitForTimeout(10000);
  if (option('shot')) await page.screenshot({ path: option('shot') });
  await Promise.all(counted);
  await browser.close();
} catch (e) {
  wrong.push(e.message);
} finally {
  relay.kill();
}
console.log(`a first visit to ${page0}: ${(bytes / 1048576).toFixed(2)} MB in ${files} files`);
if (option('out')) writeFileSync(option('out'), JSON.stringify({ bytes, files }));
for (const w of [...new Set(wrong)]) console.error(`x ${w}`);
process.exit(wrong.length ? 1 : 0);
