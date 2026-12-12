#!/usr/bin/env node
// Draws the README's badges from what the CI workflows said, with no badge service in between (Matt, 2026-12-11).
//
//   node tool/ci/badges.mjs draw <a checkout of the results branch>   badges/<repo>/<check>.svg, a page of results for
//                                                                     each repository, and all of them in README.md
//   node tool/ci/badges.mjs table [branch]                            the table in Uplink's README.md
//
// Each workflow leaves status/<repo>/<check>.json on glyph's ci-status branch ({"repo","check","state","says","commit",
// "at","run"}, and where it has more to say "note", and "tests": false for a check that ran no tests). A badge never
// says more than its file does: no file is "no result yet" in grey, one that can't be read is "result unreadable" in
// grey, and one older than OLD_DAYS says its age and is no longer green. Green is only for a check that passed lately.
//
// tool/ci/ci-badges.sh runs `draw` on the branch itself: at the end of messaging-parts.yml, and from messaging-badges.yml
// after the other workflows and once a day, since a badge's age has to be drawn too. tool/ci/badges.test.mjs tests it.
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';

export const OLD_DAYS = 14;

/** Uplink, then its submodules in .gitmodules' order. The SDK is tested beside them and is not in the app. */
export const PARTS = [
  'glacier-flutter', 'uplink-relay', 'uplink-p2p', 'uplink-voicefx', 'uplink-bridges', 'uplink-keys-extension', 'uplink-icons',
  'uplink-notes', 'uplink-docs', 'uplink-crypto', 'uplink-routes', 'uplink-plugin-kit', 'uplink-voice', 'uplink-plugins',
];
const COLUMNS = { tests: 'Tests', quality: 'Quality', security: 'Security' };
/** Uplink's own tests are its `unit` check. The rest have no column, so their badges carry their names. */
const NAMED = { e2e: 'End to end', coverage: 'Coverage', builds: 'Builds' };
const WORDS = { unit: 'Unit tests', ...COLUMNS, ...NAMED };

export const LISTED = [
  ...['unit', 'quality', 'security', 'e2e', 'coverage', 'builds'].map((c) => ['Uplink', c]),
  ...PARTS.flatMap((r) => Object.keys(COLUMNS).map((c) => [r, c])),
  ['uplink-sdk', 'tests'],
];

// White on each is 4.5 to 1 or better, and each stands out from GitHub's white and its dark grey alike.
const COLOURS = { passed: '#1a7f37', checked: '#3f6a8f', failed: '#cf222e', old: '#9a6700', none: '#6a737d', name: '#424a53' };

// --- What a status file comes to -------------------------------------------------------------------------------------

const DAY = 864e5;
const age = (ms) => {
  const d = Math.floor(ms / DAY);
  return d < 60 ? `${Math.floor(d / 7)} weeks ago` : d < 730 ? `${Math.floor(d / 30.4)} months ago` : `${Math.floor(d / 365)} years ago`;
};
const unread = (why) => ({ says: 'result unreadable', colour: COLOURS.none, why });

/** What the badge says and its colour, from a status file's words ([text], null where there is none). */
export function read(text, { repo, check, now = Date.now() }) {
  if (text == null) return { says: 'no result yet', colour: COLOURS.none };
  let s;
  try { s = JSON.parse(text); } catch { return unread('not JSON'); }
  if (s === null || typeof s !== 'object' || Array.isArray(s)) return unread('not a status');
  if (s.repo !== repo || s.check !== check) return unread('of another check');
  if (!['passed', 'failed', 'unknown'].includes(s.state)) return unread('no such state');
  const at = typeof s.at === 'string' && /^\d{4}-\d\d-\d\dT\d\d:\d\d/.test(s.at) ? Date.parse(s.at) : NaN;
  // A result with no date, or one from tomorrow, could be any age.
  if (Number.isNaN(at) || at > now + DAY) return unread('no date');
  const words = typeof s.says === 'string' && s.says.trim() ? s.says.replace(/\s+/g, ' ').trim() : s.state === 'unknown' ? 'no result' : s.state;
  const old = now - at > OLD_DAYS * DAY;
  return {
    says: old ? `${words}, ${age(now - at)}` : words,
    colour: s.state === 'failed' ? COLOURS.failed : s.state === 'unknown' ? COLOURS.none : old ? COLOURS.old : s.tests === false ? COLOURS.checked : COLOURS.passed,
    at: new Date(at),
    // Only a run's own page on GitHub is linked, and only a commit is called one.
    run: /^https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/actions\/runs\/\d+(\/[\w/]*)?$/.test(s.run) ? s.run : null,
    commit: /^[0-9a-f]{7,40}$/.test(s.commit) ? s.commit : null,
    note: typeof s.note === 'string' ? s.note.replace(/\s+/g, ' ').trim() : '',
  };
}

// --- A badge ---------------------------------------------------------------------------------------------------------

const xml = (s) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`).replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ud800-\udfff\ufffe\uffff]/g, '');

// Arial's widths from space to ~, in thousandths of the size. The text is drawn at the width this gives it whatever font
// the reader has (textLength), so it always fits.
const ARIAL = [
  278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556,
  1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556,
  333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584,
];
const SIZE = 12;
const width = (s) => Math.round([...s].reduce((w, c) => w + (ARIAL[c.codePointAt(0) - 32] ?? 800), 0) * SIZE / 100) / 10;
const LONGEST = 34;
const short = (s) => ([...s].length <= LONGEST ? s : `${[...s].slice(0, LONGEST - 1).join('').trimEnd()}…`);

/** The badge: [says] on its colour, after [name] on grey where it carries its own. */
export function svg({ says, colour, title, name }) {
  const pad = 7, parts = [...(name ? [[name, COLOURS.name]] : []), [short(says), colour]];
  let x = 0;
  const drawn = parts.map(([text, fill]) => {
    const w = width(text), at = x, wide = Math.ceil(w + pad * 2);
    x += wide;
    return { fill, text, w, at, wide, mid: at + wide / 2 };
  });
  return [
    `<svg xmlns="http://www.w3.org/2000/svg" width="${x}" height="20" viewBox="0 0 ${x} 20" role="img" aria-label="${xml(title)}">`,
    `<title>${xml(title)}</title>`,
    `<clipPath id="r"><rect width="${x}" height="20" rx="4"/></clipPath>`,
    `<g clip-path="url(#r)">${drawn.map((d) => `<rect x="${d.at}" width="${d.wide}" height="20" fill="${d.fill}"/>`).join('')}</g>`,
    `<g fill="#fff" font-family="Arial,Helvetica,'Liberation Sans',sans-serif" font-size="${SIZE}" text-anchor="middle">`,
    ...drawn.map((d) => `<text x="${d.mid}" y="14.2" textLength="${d.w}" lengthAdjust="spacingAndGlyphs">${xml(d.text)}</text>`),
    '</g></svg>',
    '',
  ].join('\n');
}

// --- The branch ------------------------------------------------------------------------------------------------------

const md = (s) => s.replace(/[\\`*_{}[\]()#+!|<>&~@]/g, (c) => `&#${c.charCodeAt(0)};`);
const plain = (name) => /^[\w.-]+$/.test(name) && !name.startsWith('.');
const day = (d) => d.toISOString().replace('T', ' ').slice(0, 16) + ' UTC';

/** Everything there is to draw: what the README lists, and whatever else a workflow has said. */
function all(root) {
  const list = [...LISTED], has = new Set(list.map((l) => l.join('/')));
  for (const repo of existsSync(join(root, 'status')) ? readdirSync(join(root, 'status')).sort() : []) {
    if (!plain(repo)) continue;
    let files = [];
    try { files = readdirSync(join(root, 'status', repo)).sort(); } catch { continue; }
    for (const f of files) {
      const check = f.replace(/\.json$/, '');
      if (f !== check && plain(check) && !has.has(`${repo}/${check}`)) list.push([repo, check]);
    }
  }
  return list;
}

/** Draws badges/, results/ and README.md in [root] from its status/. */
export function draw(root, { now = Date.now() } = {}) {
  for (const d of ['badges', 'results']) rmSync(join(root, d), { recursive: true, force: true });
  const sections = new Map();
  for (const [repo, check] of all(root)) {
    const file = join(root, 'status', repo, `${check}.json`);
    let text = null;
    try { text = readFileSync(file, 'utf8'); } catch (e) { if (e.code !== 'ENOENT') text = ''; }
    const r = read(text, { repo, check, now });
    const what = WORDS[check] ?? check.charAt(0).toUpperCase() + check.slice(1);
    mkdirSync(join(root, 'badges', repo), { recursive: true });
    writeFileSync(join(root, 'badges', repo, `${check}.svg`), svg({ ...r, title: `${repo}, ${what.toLowerCase()}: ${r.says}`, name: NAMED[check] }));
    // Uplink's commits reach GitHub with a release, so only the parts' are sure to be there to link.
    const commit = !r.commit ? '' : repo === 'Uplink' ? `\`${r.commit.slice(0, 8)}\`` : `[\`${r.commit.slice(0, 8)}\`](https://github.com/UplinkMessenger/${repo}/commit/${r.commit})`;
    const row = `| ${what} | ![](badges/${repo}/${check}.svg) | ${r.run ? `[The run](${r.run})` : ''} | ${r.at ? day(r.at) : ''} | ${commit} | ${md([r.why, r.note].filter(Boolean).join('; '))} |`;
    sections.set(repo, [...(sections.get(repo) ?? []), row]);
  }
  const rowsOf = (rows) => ['| Check | Result | | When | Commit | |', '| --- | --- | --- | --- | --- | --- |', ...rows];
  mkdirSync(join(root, 'results'), { recursive: true });
  for (const [repo, rows] of sections) {
    writeFileSync(join(root, 'results', `${repo}.md`), [
      `# ${repo}`, '',
      `The last result of each check on [${repo}](https://github.com/UplinkMessenger/${repo}). [Every repository's](../README.md)`, '',
      ...rowsOf(rows).map((r) => r.replace('![](badges/', '![](../badges/')), '',
    ].join('\n'));
  }
  writeFileSync(join(root, 'README.md'), [
    "# Uplink's checks",
    '',
    'The last result of each check on [Uplink](https://github.com/UplinkMessenger/Uplink) and on the repositories it is built from, each with',
    `its run. The badges in Uplink's README are drawn from these. A result more than ${OLD_DAYS} days old says so.`,
    '',
    'This branch is written by the workflows (`tool/ci/` in Uplink): `status/` is what each of them said, `badges/` is drawn from it.',
    ...[...sections].flatMap(([repo, rows]) => ['', `## ${repo}`, '', ...rowsOf(rows)]),
    '',
  ].join('\n'));
}

// --- The README's table ----------------------------------------------------------------------------------------------

const GLYPH = 'InfamousVague/glyph';

/** The table in Uplink's README.md, and the SDK's line under it. A badge opens its repository's page of results, whose rows link to the runs: a README can't name a run. */
export function table(branch = 'ci-status') {
  const badge = (repo, check) => `<a href="https://github.com/${GLYPH}/blob/${branch}/results/${repo}.md"><img align="absmiddle" alt="${repo}: ${WORDS[check].toLowerCase()}" src="https://raw.githubusercontent.com/${GLYPH}/${branch}/badges/${repo}/${check}.svg"></a>`;
  // GitHub shrinks a table's pictures to fit a phone, down to the width of their column's heading and no further. With the
  // headings this wide the badges stay as they are, and the table scrolls.
  const heading = (c) => `    <th align="left">${c}${'&nbsp;'.repeat(Math.max(0, Math.round((118 - width(c) * 1.4) / 4.4)))}</th>`;
  const row = (repo, tests) => `    <td><a href="https://github.com/UplinkMessenger/${repo}">${repo}</a></td>\n${[tests, 'quality', 'security'].map((c) => `    <td>${badge(repo, c)}</td>`).join('\n')}`;
  return [
    '<!-- Made by tool/ci/badges.mjs table: change it there. -->',
    '<table>',
    `  <tr>\n    <th align="left">Repository</th>\n${Object.values(COLUMNS).map(heading).join('\n')}\n  </tr>`,
    `  <tr>\n${row('Uplink', 'unit').replace('<td>', '<td rowspan="2">')}\n  </tr>`,
    `  <tr>\n    <td colspan="3">\n${Object.keys(NAMED).map((c) => `      ${badge('Uplink', c)}`).join('\n')}\n    </td>\n  </tr>`,
    ...PARTS.map((r) => `  <tr>\n${row(r, 'tests')}\n  </tr>`),
    '</table>',
    '',
    `[uplink-sdk](https://github.com/UplinkMessenger/uplink-sdk), for building on Uplink, is not in the app and is tested with them: ${badge('uplink-sdk', 'tests')}`,
  ].join('\n');
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const [what, where] = process.argv.slice(2);
  if (what === 'draw' && where) draw(where);
  else if (what === 'table') console.log(table(where));
  else {
    console.error('node tool/ci/badges.mjs draw <folder> | table [branch]');
    process.exit(64);
  }
}
