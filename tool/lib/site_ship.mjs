#!/usr/bin/env node
/**
 * The site as it ships (tool/deploy-site.mjs): a copy of site/ in a folder of its own, made for whoever reads the
 * pages without running them (search engines, and AI crawlers and assistants), with site/ itself left as it is.
 *
 *   - Every page's HTML comments go. They are notes for whoever edits the page, and a crawler reads them as the page's
 *     text. What is inside <script>, <style>, <textarea> and <title> is left alone, and so are conditional comments.
 *   - The home page says the versions out now, read from the releases' own feeds (apk.json, mac.json, windows.json and
 *     linux.json on the live site), where its script fills them in only in a browser: the tag over the hero's heading
 *     and the app's softwareVersion in its JSON-LD (Android's), each download's "Version … · … MB", and each
 *     computer's download shown. A feed that does not answer leaves its part as the page has it, for the script to fill.
 *
 * So the live site's pages differ from site/'s by these alone. To compare the live site with a commit, compare it with
 * that commit's site/ as it would ship:
 *
 *   node tool/lib/site_ship.mjs <site folder> <folder to write the shipped copy to>
 */
import { cpSync, mkdtempSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

/** Where the feeds are read: the site's first address (tool/deploy-site.mjs's DOMAIN). */
export const FEEDS_FROM = 'https://satellite.im';
const FEEDS = ['apk', 'mac', 'windows', 'linux'];

// Elements whose text is not markup: a "<!--" in them is not a comment.
const RAW = /<(script|style|textarea|title)\b[^>]*>[\s\S]*?<\/\1\s*>/gi;
// A comment, never past its own end, and not a conditional one (<!--[if …]>, <!-->, <!--<![endif]-->).
const COMMENT = String.raw`<!--(?![\[>]|<!\[endif)(?:(?!-->)[\s\S])*-->`;
const ALONE = new RegExp(String.raw`\n[ \t]*${COMMENT}[ \t]*(?=\r?\n)`, 'g');
const INLINE = new RegExp(COMMENT, 'g');

/** [html] without its comments; a comment alone on its line takes the line with it. */
export function stripComments(html) {
  const strip = (s) => s.replace(ALONE, '').replace(INLINE, '');
  let out = '';
  let at = 0;
  for (const m of html.matchAll(RAW)) {
    out += strip(html.slice(at, m.index)) + m[0];
    at = m.index + m[0].length;
  }
  return out + strip(html.slice(at));
}

const SAFE = /^[A-Za-z0-9._-]+$/;
const VERSION = /^\d+(\.\d+){1,3}$/;

/**
 * The home page [html] with the versions in [feeds] ({ apk, mac, windows, linux }: each feed's JSON, or missing)
 * written in, as its script writes them in a browser.
 */
export function withVersions(html, feeds) {
  for (const id of FEEDS) {
    const info = feeds[id];
    if (!info || typeof info.version !== 'string' || !VERSION.test(info.version)) continue;
    // The Mac's download is its disk image where the release made one, as the page's script reads it.
    const file = info.dmg && SAFE.test(String(info.dmg.url)) ? info.dmg : info;
    const bytes = file.bytes ?? info.bytes;
    const words = `Version ${info.version}${Number.isFinite(bytes) ? ` · ${(bytes / 1e6).toFixed(1)} MB` : ''}`;
    html = html.replace(new RegExp(`(<small\\s+data-version="${id}">)[^<]*(</small>)`, 'g'), (_, a, b) => a + words + b);
    html = html.replace(new RegExp(`<[a-z]+\\b[^>]*\\sdata-feed="${id}"[^>]*>`, 'g'), (tag) => tag.replace(/\s+hidden(?=[\s>])/, ''));
    if (id === 'apk') {
      html = html.replace(/(<b id="now">)[^<]*(<\/b>)/, (_, a, b) => a + info.version + b);
      html = html.replace(/("softwareVersion":")[^"]*(")/, (_, a, b) => a + info.version + b);
    }
  }
  return html;
}

/** Each release's feed from [origin], or nothing for it where it doesn't answer in time. */
export async function readFeeds(origin = FEEDS_FROM) {
  const feeds = {};
  await Promise.all(FEEDS.map(async (id) => {
    try {
      const res = await fetch(`${origin}/${id}.json?t=${Date.now()}`, { cache: 'no-store', signal: AbortSignal.timeout(10000) });
      if (res.ok) feeds[id] = await res.json();
    } catch {
      // Left as the page has it.
    }
  }));
  return feeds;
}

/** Every .html file under [dir]. */
const pages = (dir) => readdirSync(dir, { recursive: true }).map(String).filter((f) => f.endsWith('.html')).map((f) => join(dir, f));

/**
 * [siteDir] copied into [into] (a new folder in the temp folder where none is given) and made as it ships, with the
 * versions in [feeds] (readFeeds()'s). Returns the copy, the temp folder made for it (for the caller to remove), and
 * what was done, in words.
 */
export function shipCopy(siteDir, feeds, into) {
  const temp = into ? null : mkdtempSync(join(tmpdir(), 'uplink-ship-'));
  const dir = into ?? join(temp, 'site');
  cpSync(siteDir, dir, { recursive: true, preserveTimestamps: true });
  let stripped = 0;
  for (const page of pages(dir)) {
    const html = readFileSync(page, 'utf8');
    let out = stripComments(html);
    if (out !== html) stripped++;
    // The pages that show a version: the home page's hero and the download page (site/download), since the site was
    // dealt onto pages of its own (2026-12-11).
    if (page === join(dir, 'index.html') || page === join(dir, 'download', 'index.html')) out = withVersions(out, feeds);
    if (out !== html) writeFileSync(page, out);
  }
  const got = FEEDS.filter((id) => feeds[id]?.version).map((id) => `${id} ${feeds[id].version}`);
  return { dir, temp, words: `${stripped} pages without their comments; the home page's versions ${got.length ? `from ${got.join(', ')}` : 'left for its script (no feed answered)'}` };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [from, to] = process.argv.slice(2);
  if (!from || !to) {
    console.error('usage: node tool/lib/site_ship.mjs <site folder> <folder to write the shipped copy to>');
    process.exit(2);
  }
  const { words } = shipCopy(from, await readFeeds(), to);
  console.log(`${to}: ${words}`);
}
