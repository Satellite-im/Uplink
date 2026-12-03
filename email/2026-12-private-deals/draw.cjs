// Draws every picture of this email into img/ (all but logo.png, which is the site's own logo as a PNG), as
// email/2026-12-whats-new/draw.cjs did for the last one.
//
//   - The graphics: stickers, badges, small icons and the relay tile, drawn from the app's own icon kit
//     (lib/art/lucide*.dart, Phosphor's duotone under Lucide's names) in the site's look (site/uplink.css), and the
//     hero, which is the computer app's conversations screen (test/shots/mac-4-conversations-dark.png, as the site's
//     link preview is).
//   - The real screens: shared files as the site draws them (site/index.html, #features, data-ft="files"), on its
//     last frame (prefers-reduced-motion), at a computer's width and a phone's; and the Wallet plugin's own panel and
//     chat cards (test/shots/wallet-panel-solana-light.png, wallet-cards-light.png), laid on the site's starfield.
//
// Run from the repository's top, with the site served at 127.0.0.1:4174 (the "site" entry of .claude/launch.json):
//
//   PW=<a node_modules folder>/playwright node email/2026-12-private-deals/draw.cjs
//
const fs = require('fs');
const path = require('path');
const { chromium } = require(process.env.PW || 'playwright');
const ROOT = path.resolve(__dirname, '../..'), OUT = path.join(__dirname, 'img');
const SITE = process.env.SITE || 'http://127.0.0.1:4174/';
const SHOTS = `file://${ROOT}/test/shots`;

const icons = {};
for (const f of ['lib/art/lucide.g.dart', 'lib/art/lucide_more.dart'])
  for (const m of fs.readFileSync(`${ROOT}/${f}`, 'utf8').matchAll(/LucideIcon\.phosphor\('([a-z0-9-]+)',\s*'([^']*)',\s*'([^']*)'\)/g))
    icons[m[1]] = { wash: m[2], line: m[3] };
const icon = (name, cls = '') => {
  const i = icons[name]; if (!i) throw new Error('no icon ' + name);
  return `<svg class="ic ${cls}" viewBox="0 0 256 256"><path d="${i.wash}" opacity=".2"/><path d="${i.line}"/></svg>`;
};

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
  ['deals', icon('folder-open'), '#4ea1ff'],
  ['relays', icon('network'), '#4cd571'],
  ['pay', icon('wallet'), '#ffb84d'],
];
const sticker = ([name, svg, hue], size = 56) => `
  <span class="stk stk--${name}" style="--s:${size}px; --hue:${hue}"><span>${svg}</span></span>`;

// Small icons: on chips and before each line of a feature's "now" and "soon".
const SMALL = ['lock', 'user-x', 'code', 'circle-check', 'hourglass', 'mail'];
const BADGES = ['audio-lines', 'message-circle', 'laptop', 'shield-check'];

// The relay tile: relays as the kit's hard drives on rings, joined to the one in the middle.
const NODES = [[-170, -40], [-110, 62], [0, -78], [118, 58], [176, -36], [-46, 84], [60, -2]].slice(0, 6);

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

  /* A tile: stars, a wash of the feature's colour, and its sticker. */
  .tile { position: relative; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  .tile::before { content: ""; position: absolute; inset: 0; background: radial-gradient(60% 90% at 50% 55%, color-mix(in srgb, var(--hue) 30%, transparent), transparent 70%); }
  .tile > .stk { position: absolute; left: 50%; top: 50%; margin: calc(var(--s) / -2) 0 0 calc(var(--s) / -2); box-shadow: inset 0 0 0 2px #fff, inset 0 0 0 3.25px rgba(4,4,6,.9), 0 0 0 1px rgba(4,4,6,.6), 0 14px 40px color-mix(in srgb, var(--hue) 55%, transparent); }
  .ring { position: absolute; left: 50%; top: 50%; border: 1px solid rgba(255,255,255,.13); border-radius: 50%; transform: translate(-50%, -50%); }
  .wires { position: absolute; inset: 0; }
  .node { position: absolute; width: 40px; height: 40px; margin: -20px 0 0 -20px; display: grid; place-items: center; border: 1.5px solid #fff; border-radius: 5px; transform: skewX(-10deg); color: #fff; background: #0d0d12; }
  .node .ic { width: 21px; height: 21px; transform: skewX(10deg); }
  .node--dim { opacity: .55; }

  .small { width: 22px; height: 22px; color: #fff; }
  .small--gold { color: #f4c869; }
  .small--green { color: #7ee0a1; }
  .badge { display: inline-grid; place-items: center; width: 52px; height: 46px; }
  .badge > span { width: 42px; height: 42px; display: grid; place-items: center; border: 1.5px solid #fff; border-radius: 5px; transform: skewX(-10deg); color: #fff; }
  .badge .ic { width: 23px; height: 23px; transform: skewX(10deg); }

  /* The hero: the app's own window, on stars. */
  #hero { position: relative; width: 568px; height: 400px; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  #hero::before { content: ""; position: absolute; inset: 0; background: radial-gradient(70% 60% at 50% 0%, rgba(255,255,255,.13), transparent 70%); }
  #hero img { position: absolute; left: 24px; top: 26px; width: 520px; border-radius: 10px; box-shadow: 0 0 0 1px rgba(255,255,255,.2), 0 30px 70px rgba(0,0,0,.9); }
  #hero-m { position: relative; width: 366px; height: 300px; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  #hero-m::before { content: ""; position: absolute; inset: 0; background: radial-gradient(90% 60% at 40% 0%, rgba(255,255,255,.13), transparent 70%); }
  #hero-m img { position: absolute; left: 18px; top: 22px; width: 640px; border-radius: 10px; box-shadow: 0 0 0 1px rgba(255,255,255,.2), 0 30px 70px rgba(0,0,0,.9); }

  /* The wallet: the plugin's own panel and its cards in a chat, as the app's tests draw them, on stars. */
  .wal { position: relative; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  .wal::before { content: ""; position: absolute; inset: 0; background: radial-gradient(70% 70% at 50% 30%, rgba(255,184,77,.22), transparent 70%); }
  .wal::after { content: ""; position: absolute; left: 0; right: 0; bottom: 0; height: 70px; background: linear-gradient(transparent, #040406); }
  .crop { position: absolute; overflow: hidden; box-shadow: 0 0 0 1px rgba(255,255,255,.25), 0 30px 70px rgba(0,0,0,.9); background: #fff; }
  .crop img { position: absolute; display: block; }
  #screen-wallet { width: 534px; height: 400px; }
  #screen-wallet-m { width: 334px; height: 380px; }
</style>
<div class="row">
  ${FEATURES.map((f) => `<span class="shot-stk" id="stk-${f[0]}">${sticker(f)}</span>`).join('')}
  ${BADGES.map((n) => `<span class="badge" id="badge-${n}"><span>${icon(n)}</span></span>`).join('')}
</div>
<div class="row">
  ${SMALL.map((n) => `<span id="small-${n}">${icon(n, 'small' + (n === 'hourglass' ? ' small--gold' : n === 'circle-check' ? ' small--green' : ''))}</span>`).join('')}
</div>
<div class="row" style="background:#222">
  <div class="tile" id="tile-relays" style="width:534px;height:220px;--hue:#4cd571">
    <i class="ring" style="width:170px;height:170px"></i><i class="ring" style="width:300px;height:300px"></i><i class="ring" style="width:440px;height:440px"></i>
    <svg class="wires" viewBox="-267 -110 534 220">
      ${NODES.map(([x, y]) => `<line x1="0" y1="0" x2="${x}" y2="${y}" stroke="rgba(76,213,113,.55)" stroke-width="1.5" stroke-dasharray="4 5"/>`).join('')}
      <line x1="-170" y1="-40" x2="-110" y2="62" stroke="rgba(255,255,255,.18)" stroke-width="1"/>
      <line x1="118" y1="58" x2="176" y2="-36" stroke="rgba(255,255,255,.18)" stroke-width="1"/>
      <line x1="0" y1="-78" x2="176" y2="-36" stroke="rgba(255,255,255,.12)" stroke-width="1"/>
    </svg>
    ${NODES.map(([x, y], k) => `<span class="node${k % 3 === 2 ? ' node--dim' : ''}" style="left:${267 + x}px;top:${110 + y}px">${icon('hard-drive')}</span>`).join('')}
    ${sticker(FEATURES[1], 64)}
  </div>
</div>
<div class="row" style="background:#222"><div id="hero"><img src="file://${ROOT}/test/shots/mac-4-conversations-dark.png"></div>
  <div id="hero-m"><img src="file://${ROOT}/test/shots/mac-4-conversations-dark.png"></div></div>
<div class="row" style="background:#222">
  <!-- wallet-panel-solana-light.png is 824 x 1784 at 2x; the panel itself stands at x 27..797, y 101..1725. -->
  <div class="wal" id="screen-wallet">
    <div class="crop" style="left:28px; top:28px; width:250px; height:${Math.round(1624 * 250 / 770)}px; border-radius:16px;">
      <img src="${SHOTS}/wallet-panel-solana-light.png" style="width:${(824 * 250 / 770).toFixed(1)}px; left:${(-27 * 250 / 770).toFixed(1)}px; top:${(-101 * 250 / 770).toFixed(1)}px;">
    </div>
    <!-- wallet-cards-light.png: the ask, the address and two payment cards stand at x 0..640, y 120..990. -->
    <div class="crop" style="left:296px; top:64px; width:212px; height:${Math.round(866 * 196 / 640) + 16}px; border-radius:14px; padding:8px;">
      <img src="${SHOTS}/wallet-cards-light.png" style="width:${(824 * 196 / 640).toFixed(1)}px; left:8px; top:${(8 - 112 * 196 / 640).toFixed(1)}px;">
    </div>
  </div>
  <div class="wal" id="screen-wallet-m">
    <div class="crop" style="left:24px; top:24px; width:286px; height:${Math.round(1624 * 286 / 770)}px; border-radius:18px;">
      <img src="${SHOTS}/wallet-panel-solana-light.png" style="width:${(824 * 286 / 770).toFixed(1)}px; left:${(-27 * 286 / 770).toFixed(1)}px; top:${(-101 * 286 / 770).toFixed(1)}px;">
    </div>
  </div>
</div>`;

const still = { colorScheme: 'dark', reducedMotion: 'reduce' };
const jpeg = { type: 'jpeg', quality: 90 };

(async () => {
  const browser = await chromium.launch();

  // --- the graphics, and the screens laid on stars ---
  const board = path.join(require('os').tmpdir(), 'uplink-email-deals-board.html');
  fs.writeFileSync(board, html);
  let page = await (await browser.newContext({ viewport: { width: 1200, height: 1000 }, deviceScaleFactor: 2 })).newPage();
  await page.goto('file://' + board, { waitUntil: 'networkidle' });
  await page.evaluate(() => document.fonts.ready);
  // What stands on a card's face keeps a see-through ground; a tile, a screen and the hero are whole pictures.
  for (const id of [...FEATURES.map((f) => 'stk-' + f[0]), ...BADGES.map((n) => 'badge-' + n), ...SMALL.map((n) => 'small-' + n)])
    await page.locator('#' + id).screenshot({ path: `${OUT}/${id}.png`, omitBackground: true });
  for (const id of ['tile-relays', 'hero', 'hero-m', 'screen-wallet', 'screen-wallet-m'])
    await page.locator('#' + id).screenshot({ path: `${OUT}/${id}.jpg`, ...jpeg });
  fs.unlinkSync(board);

  // --- shared files, from the site ---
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
  const files = async (p, name) => {
    const card = p.locator('[data-ft="files"]');
    await card.scrollIntoViewIfNeeded();
    // The first card, open as the page loads; where nothing may move, its stage shows its last frame.
    if (!(await card.evaluate((el) => el.classList.contains('is-open')))) await card.locator('.ft-tab').click();
    await p.waitForTimeout(1500);
    // The site's card shows a book club's folder; this email is for people who send decks, so the same screen holds a
    // data room's files (the page itself is left as it is: only this picture says them).
    await card.evaluate((el) => {
      const rows = [
        { name: 'Pitch deck.pdf', hint: '18.6 MB · You', icon: 'file-text' },
        { name: 'Data room', hint: '14 files', icon: 'folder' },
        { name: 'Metrics Q3 2026.xlsx', hint: '84 KB · Maya', icon: 'file' },
        { name: 'Cap table.pdf', hint: '212 KB · Jo', icon: 'file-text' },
      ];
      el.querySelectorAll('.fd-files .fd-file').forEach((f, i) => {
        const r = rows[i];
        if (!r) return;
        f.querySelector('.fd-file__name').textContent = r.name;
        f.querySelector('.fd-file__hint').textContent = r.hint;
        f.querySelector('.gm-tile use').setAttribute('href', '/mock/icons.svg#' + r.icon);
      });
      // A fifth, where the screen has room for it (a phone's): the model behind the deck.
      const last = el.querySelectorAll('.fd-files .fd-file')[3];
      const more = last.cloneNode(true);
      more.dataset.hue = 'purple';
      more.querySelector('.fd-file__name').textContent = 'Financial model.xlsx';
      more.querySelector('.fd-file__hint').textContent = '1.4 MB · You';
      more.querySelector('.gm-tile use').setAttribute('href', '/mock/icons.svg#file');
      last.after(more);
      if (more.getBoundingClientRect().bottom > el.querySelector('.fd-foot').getBoundingClientRect().top - 4) more.remove();
      el.querySelector('.fd-bar__text small').textContent = 'Seed round';
      const drag = el.querySelector('.fd-drag span:last-child');
      if (drag) drag.innerHTML = 'Pitch deck.pdf<small>18.6 MB</small>';
      const toast = el.querySelector('.fd-toast');
      if (toast) toast.textContent = 'In Shared, for everyone in Seed round';
    });
    await p.waitForTimeout(200);
    await card.locator('.ft-stage').screenshot({ path: `${OUT}/${name}.jpg`, ...jpeg });
  };
  page = await visit(1280, false); await files(page, 'screen-files');
  page = await visit(390, true); await files(page, 'screen-files-m');

  await browser.close();
  console.log('drawn into', OUT);
})();
