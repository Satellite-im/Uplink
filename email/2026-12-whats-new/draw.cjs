// Draws every picture of this email into img/ (all but logo.png, which is the site's own logo as a PNG).
//
//   - The graphics: stickers, badges, small icons and tiles drawn from the app's own icon kit (lib/art/lucide*.dart,
//     Phosphor's duotone under Lucide's names) in the site's look (site/uplink.css), and the hero, which is the
//     computer app's conversations screen (test/shots/mac-4-conversations-dark.png, as the site's link preview is).
//   - The real screens: folder sync and the blend, photographed from the site's own drawings of them (site/index.html,
//     #features and #blends) at a computer's width and a phone's, on their last frame (prefers-reduced-motion).
//
// Run from the repository's top, with the site served at 127.0.0.1:4174 (the "site" entry of .claude/launch.json):
//
//   PW=<a node_modules folder>/playwright node email/2026-12-whats-new/draw.cjs
//
const fs = require('fs');
const path = require('path');
const { chromium } = require(process.env.PW || 'playwright');
const ROOT = path.resolve(__dirname, '../..'), OUT = path.join(__dirname, 'img');
const SITE = process.env.SITE || 'http://127.0.0.1:4174/';

const icons = {};
for (const f of ['lib/art/lucide.g.dart', 'lib/art/lucide_more.dart'])
  for (const m of fs.readFileSync(`${ROOT}/${f}`, 'utf8').matchAll(/LucideIcon\.phosphor\('([a-z0-9-]+)',\s*'([^']*)',\s*'([^']*)'\)/g))
    icons[m[1]] = { wash: m[2], line: m[3] };
const icon = (name, cls = '') => {
  const i = icons[name]; if (!i) throw new Error('no icon ' + name);
  return `<svg class="ic ${cls}" viewBox="0 0 256 256"><path d="${i.wash}" opacity=".2"/><path d="${i.line}"/></svg>`;
};
// A blend's own mark (lib/ui/circles/blend_ui.dart, site #bl-mark): three lights, white where they meet.
const blend = `<svg class="ic" viewBox="0 0 24 24"><g style="isolation:isolate"><circle cx="12" cy="8.17" r="6.96" fill="#ff2d2d" style="mix-blend-mode:screen"/><circle cx="8.27" cy="14.64" r="6.96" fill="#2dff5a" style="mix-blend-mode:screen"/><circle cx="15.73" cy="14.64" r="6.96" fill="#2d6bff" style="mix-blend-mode:screen"/></g></svg>`;

const STARS = `
    radial-gradient(1.4px 1.4px at 23px 41px, #fff 45%, transparent 55%),
    radial-gradient(1px 1px at 140px 120px, rgba(255,255,255,0.8) 45%, transparent 55%),
    radial-gradient(1.2px 1.2px at 230px 60px, rgba(255,255,255,0.65) 45%, transparent 55%),
    radial-gradient(1px 1px at 80px 250px, rgba(255,255,255,0.55) 45%, transparent 55%),
    radial-gradient(1.6px 1.6px at 301px 203px, #fff 45%, transparent 55%),
    radial-gradient(1px 1px at 190px 290px, rgba(255,255,255,0.45) 45%, transparent 55%),
    radial-gradient(1px 1px at 47px 95px, rgba(255,255,255,0.5) 45%, transparent 55%),
    radial-gradient(1px 1px at 265px 140px, rgba(255,255,255,0.6) 45%, transparent 55%),
    radial-gradient(1.2px 1.2px at 112px 18px, rgba(255,255,255,0.7) 45%, transparent 55%)`;

// name, the kit's icon, hue (lib/kit/settings_css.dart's, as site/mock/mock.css has them)
const FEATURES = [
  ['sync', icon('folder-input'), '#4ea1ff'],
  ['blend', blend, '#ffffff'],
  ['files', icon('folder'), '#ffb84d'],
  ['rec', icon('audio-lines'), '#c77dff'],
  ['radio', icon('wifi'), '#4cd571'],
];
const sticker = ([name, svg, hue], size = 56) => `
  <span class="stk stk--${name}" style="--s:${size}px; --hue:${hue}"><span>${svg}</span></span>`;

const SMALL = ['lock', 'user-x', 'code', 'smartphone', 'ellipsis', 'download', 'network', 'sparkles'];
const BADGES = ['audio-lines', 'message-circle', 'laptop', 'shield-check'];

const html = `<!doctype html><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Saira:ital,wght@1,800;1,900&display=swap" rel="stylesheet">
<style>
  * { box-sizing: border-box; }
  body { margin: 0; background: transparent; font-family: -apple-system, 'Inter', 'Segoe UI', sans-serif; }
  .row { display: flex; flex-wrap: wrap; gap: 40px; padding: 40px; align-items: flex-start; }
  .ic { display: block; fill: currentColor; }

  /* A sticker: the site's badge, filled as an open card's is, leaning forward as the logo does. */
  .shot-stk { display: inline-grid; place-items: center; width: 68px; height: 60px; }
  .stk { width: var(--s); height: var(--s); display: grid; place-items: center; background: #fff; color: #040406;
         border-radius: 11px; transform: skewX(-10deg); box-shadow: inset 0 0 0 2px #fff, inset 0 0 0 3.25px rgba(4,4,6,.9); }
  .stk > span { transform: skewX(10deg); display: grid; place-items: center; }
  .stk .ic { width: calc(var(--s) * .56); height: calc(var(--s) * .56); }
  .stk--blend { background: #040406; box-shadow: inset 0 0 0 2px #fff; }
  .stk--blend .ic { width: calc(var(--s) * .62); height: calc(var(--s) * .62); }

  /* A tile: stars, a wash of the feature's colour, and its sticker. */
  .tile { position: relative; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  .tile::before { content: ""; position: absolute; inset: 0; background: radial-gradient(60% 90% at 50% 55%, color-mix(in srgb, var(--hue) 34%, transparent), transparent 70%); }
  .tile .stk { position: absolute; left: 50%; top: 50%; margin: calc(var(--s) / -2) 0 0 calc(var(--s) / -2); box-shadow: inset 0 0 0 2px #fff, inset 0 0 0 3.25px rgba(4,4,6,.9), 0 0 0 1px rgba(4,4,6,.6), 0 14px 40px color-mix(in srgb, var(--hue) 55%, transparent); }
  .ghost { position: absolute; right: -34px; bottom: -46px; width: 190px; height: 190px; color: #fff; opacity: .06; transform: rotate(-10deg); }
  .ring { position: absolute; left: 50%; top: 50%; border: 1px solid rgba(255,255,255,.13); border-radius: 50%; transform: translate(-50%, -50%); }

  /* files: the pieces a file goes up in */
  .pieces { position: absolute; left: 50%; bottom: 20px; transform: translateX(-50%); display: flex; gap: 3px; }
  .pieces i { width: 7px; height: 12px; border-radius: 2px; background: var(--hue); }
  .pieces i:nth-last-child(-n+6) { background: rgba(255,255,255,.16); }
  /* recording: a lane for each voice, in the recorder's own track colours */
  .lanes { position: absolute; inset: 0; display: flex; flex-direction: column; justify-content: center; gap: 15px; }
  .lane { height: 22px; display: flex; align-items: center; gap: 3px; padding: 0 14px; }
  .lane i { flex: 1; border-radius: 2px; background: var(--c); opacity: .5; }
  /* radio: rings going out */
  .arc { position: absolute; left: 50%; top: 50%; border: 1.5px solid color-mix(in srgb, var(--hue) 70%, transparent); border-radius: 50%; transform: translate(-50%, -50%); }

  .small { width: 22px; height: 22px; color: #fff; }
  .small--gold { color: #f4c869; }
  .badge { display: inline-grid; place-items: center; width: 52px; height: 46px; }
  .badge > span { width: 42px; height: 42px; display: grid; place-items: center; border: 1.5px solid #fff; border-radius: 5px; transform: skewX(-10deg); color: #fff; }
  .badge .ic { width: 23px; height: 23px; transform: skewX(10deg); }

  /* The hero: the app's own window, on stars. */
  #hero { position: relative; width: 568px; height: 400px; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  #hero::before { content: ""; position: absolute; inset: 0; background: radial-gradient(70% 60% at 50% 0%, rgba(255,255,255,.13), transparent 70%); }
  #hero img { position: absolute; left: 24px; top: 26px; width: 520px; border-radius: 10px; box-shadow: 0 0 0 1px rgba(255,255,255,.2), 0 30px 70px rgba(0,0,0,.9); }
  /* On a phone the same window is drawn larger and runs off the right and the foot, so its words can be read. */
  #hero-m { position: relative; width: 366px; height: 300px; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  #hero-m::before { content: ""; position: absolute; inset: 0; background: radial-gradient(90% 60% at 40% 0%, rgba(255,255,255,.13), transparent 70%); }
  #hero-m img { position: absolute; left: 18px; top: 22px; width: 640px; border-radius: 10px; box-shadow: 0 0 0 1px rgba(255,255,255,.2), 0 30px 70px rgba(0,0,0,.9); }
</style>
<div class="row">
  ${FEATURES.map((f) => `<span class="shot-stk" id="stk-${f[0]}">${sticker(f)}</span>`).join('')}
  ${BADGES.map((n) => `<span class="badge" id="badge-${n}"><span>${icon(n)}</span></span>`).join('')}
</div>
<div class="row">
  ${SMALL.map((n) => `<span id="small-${n}">${icon(n, 'small' + (n === 'sparkles' ? ' small--gold' : ''))}</span>`).join('')}
</div>
<div class="row" style="background:#222">
  <div class="tile" id="tile-files" style="width:274px;height:150px;--hue:#ffb84d">
    <i class="ring" style="width:150px;height:150px"></i><i class="ring" style="width:250px;height:250px"></i>
    <span class="pieces">${'<i></i>'.repeat(24)}</span>
    ${sticker(FEATURES[2], 64).replace('class="stk', 'style="--s:64px;--hue:#ffb84d;top:44%" class="stk')}
  </div>
  <div class="tile" id="tile-rec" style="width:274px;height:150px;--hue:#c77dff">
    <span class="lanes">${[['#7ee0a1', 11], ['#b79cff', 29], ['#4ea1ff', 47], ['#ffb84d', 5]].map(([c, seed]) => `<span class="lane" style="--c:${c}">${Array.from({ length: 62 }, (_, k) => { const v = Math.abs(Math.sin(k * 0.61 + seed) * Math.sin(k * 0.17 + seed * 1.7)); return `<i style="height:${Math.round(3 + v * 19)}px"></i>`; }).join('')}</span>`).join('')}</span>
    ${sticker(FEATURES[3], 64)}
  </div>
  <div class="tile" id="tile-radio" style="width:250px;height:188px;--hue:#4cd571">
    <i class="arc" style="width:120px;height:120px;opacity:.9"></i><i class="arc" style="width:190px;height:190px;opacity:.55"></i><i class="arc" style="width:270px;height:270px;opacity:.3"></i><i class="arc" style="width:360px;height:360px;opacity:.15"></i>
    ${sticker(FEATURES[4], 64)}
  </div>
</div>
<div class="row" style="background:#222"><div id="hero"><img src="file://${ROOT}/test/shots/mac-4-conversations-dark.png"></div>
  <div id="hero-m"><img src="file://${ROOT}/test/shots/mac-4-conversations-dark.png"></div></div>`;

const still = { colorScheme: 'dark', reducedMotion: 'reduce' };
const jpeg = { type: 'jpeg', quality: 90 };

(async () => {
  const browser = await chromium.launch();

  // --- the graphics ---
  const board = path.join(require('os').tmpdir(), 'uplink-email-board.html');
  fs.writeFileSync(board, html);
  let page = await (await browser.newContext({ viewport: { width: 1100, height: 1000 }, deviceScaleFactor: 2 })).newPage();
  await page.goto('file://' + board, { waitUntil: 'networkidle' });
  await page.evaluate(() => document.fonts.ready);
  // What stands on a card's face keeps a see-through ground; a tile and the hero are whole pictures.
  for (const id of [...FEATURES.slice(0, 4).map((f) => 'stk-' + f[0]), ...BADGES.map((n) => 'badge-' + n), ...SMALL.map((n) => 'small-' + n)])
    await page.locator('#' + id).screenshot({ path: `${OUT}/${id}.png`, omitBackground: true });
  for (const id of ['tile-files', 'tile-rec', 'tile-radio', 'hero', 'hero-m'])
    await page.locator('#' + id).screenshot({ path: `${OUT}/${id}.jpg`, ...jpeg });
  fs.unlinkSync(board);

  // --- the real screens, from the site ---
  const visit = async (width, mobile) => {
    const ctx = await browser.newContext({ viewport: { width, height: 900 }, deviceScaleFactor: 2, isMobile: mobile, hasTouch: mobile, ...still });
    const p = await ctx.newPage();
    await p.goto(SITE, { waitUntil: 'load' });
    await p.evaluate(() => document.fonts.ready);
    await p.waitForTimeout(800);
    // The site's bar stays at the window's top and would lie over whatever is photographed under it.
    await p.addStyleTag({ content: 'header.u-bar { visibility: hidden !important; }' });
    return p;
  };
  const sync = async (p, name) => {
    const card = p.locator('[data-ft="sync"]');
    await card.scrollIntoViewIfNeeded();
    await card.locator('.ft-tab').click();   // chosen by hand: where nothing may move, its stage shows its last frame
    await p.waitForTimeout(1500);
    await card.locator('.ft-stage').screenshot({ path: `${OUT}/${name}.jpg`, ...jpeg });
  };
  const blendShot = async (p, name) => {
    const b = p.locator('#blends .bl-board');
    await b.scrollIntoViewIfNeeded();
    await p.waitForTimeout(900);
    await b.screenshot({ path: `${OUT}/${name}.jpg`, ...jpeg });
  };
  page = await visit(1280, false); await sync(page, 'screen-sync');
  page = await visit(880, false); await blendShot(page, 'screen-blend');   // the narrowest it stays side by side
  page = await visit(390, true); await sync(page, 'screen-sync-m'); await blendShot(page, 'screen-blend-m');

  await browser.close();
  console.log('drawn into', OUT);
})();
