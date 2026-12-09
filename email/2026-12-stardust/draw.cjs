// Draws the pictures of the Stardust email into img/ (logo.png and the small check, lock, hourglass and mail icons are
// copied from email/2026-12-private-deals/img, as they were drawn there).
//
//   - The graphics: the Stardust sticker, the testnet-to-mainnet tile and the badges for each way to earn and spend,
//     drawn from the app's own icon kit (packages/uplink_icons, Phosphor's duotone under Lucide's names) in the site's
//     look (site/uplink.css): white skewed stickers, outlined skewed badges, the starfield and a wash of colour.
//   - The real screens: the shop and the Earn Stardust guide as the app's tests draw them (test/shots/shop-galaxy-light,
//     stardust-guide-invite-light, stardust-guide-wallet-light) and nameplates in a members list
//     (circle-members-nameplates-dark), laid on the site's starfield, at a computer's width and a phone's.
//
// Run from the repository's top (nothing needs serving):
//
//   PW=<a node_modules folder>/playwright node email/2026-12-stardust/draw.cjs
//
const fs = require('fs');
const path = require('path');
const { chromium } = require(process.env.PW || 'playwright');
const ROOT = path.resolve(__dirname, '../..'), OUT = path.join(__dirname, 'img');
const SHOTS = `file://${ROOT}/test/shots`;

const icons = {};
for (const f of ['packages/uplink_icons/lib/lucide.g.dart', 'packages/uplink_icons/lib/lucide_more.dart'])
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

const GOLD = '#f4c869';
const sticker = (name, size, gold) => `
  <span class="stk${gold ? ' stk--gold' : ''}" style="--s:${size}px">${'<span>' + icon(name) + '</span>'}</span>`;

// Stickers before a section's kicker (the deals email's stk-*): Stardust, earning, spending, the move.
const STICKERS = [['stardust', 'sparkles'], ['earn', 'user-plus'], ['spend', 'store'], ['move', 'rocket']];
// Badges for each way to earn and to spend: outlined, leaning forward, as the site's.
const BADGES = ['sparkles', 'user-plus', 'hard-drive', 'bug', 'send', 'arrow-down-to-line', 'wand-sparkles', 'globe', 'wallet'];

// The move: a test network's flask on the left, the main network's rocket on the right, Stardust between, on rings.
const tile = (id, w, h) => `
  <div class="tile" id="${id}" style="width:${w}px;height:${h}px">
    <i class="ring" style="width:${h * .62}px;height:${h * .62}px"></i><i class="ring" style="width:${h * 1.1}px;height:${h * 1.1}px"></i><i class="ring" style="width:${h * 1.7}px;height:${h * 1.7}px"></i>
    <svg class="wires" viewBox="0 0 ${w} ${h}">
      <line x1="${w * .17 + 34}" y1="${h / 2}" x2="${w / 2 - 54}" y2="${h / 2}" stroke="rgba(255,255,255,.4)" stroke-width="1.5" stroke-dasharray="4 5"/>
      <line x1="${w / 2 + 54}" y1="${h / 2}" x2="${w * .83 - 40}" y2="${h / 2}" stroke="rgba(244,200,105,.8)" stroke-width="1.5" stroke-dasharray="4 5"/>
      <path d="M${w * .83 - 46} ${h / 2 - 6} l8 6 -8 6" fill="none" stroke="rgba(244,200,105,.9)" stroke-width="1.5"/>
    </svg>
    <span class="net net--dim" style="left:${w * .17}px;top:${h / 2}px">${icon('flask-conical')}<b>Testnet</b></span>
    <span class="net net--gold" style="left:${w * .83}px;top:${h / 2}px">${icon('rocket')}<b>Mainnet</b></span>
    ${sticker('sparkles', Math.round(h * .3), true)}
  </div>`;

const html = `<!doctype html><meta charset="utf-8">
<style>
  * { box-sizing: border-box; }
  body { margin: 0; background: transparent; font-family: -apple-system, 'Inter', 'Segoe UI', sans-serif; }
  .row { display: flex; flex-wrap: wrap; gap: 40px; padding: 40px; align-items: flex-start; }
  .ic { display: block; fill: currentColor; }

  .shot-stk { display: inline-grid; place-items: center; width: 68px; height: 60px; }
  .stk { width: var(--s); height: var(--s); display: grid; place-items: center; background: #fff; color: #040406;
         border-radius: 11px; transform: skewX(-10deg); box-shadow: inset 0 0 0 2px #fff, inset 0 0 0 3.25px rgba(4,4,6,.9); }
  .stk--gold { color: #8a5a00; }
  .stk > span { transform: skewX(10deg); display: grid; place-items: center; }
  .stk .ic { width: calc(var(--s) * .56); height: calc(var(--s) * .56); }

  .tile { position: relative; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  .tile::before { content: ""; position: absolute; inset: 0; background: radial-gradient(55% 90% at 50% 55%, rgba(244,200,105,.32), transparent 70%); }
  .tile > .stk { position: absolute; left: 50%; top: 50%; margin: calc(var(--s) / -2) 0 0 calc(var(--s) / -2);
                 box-shadow: inset 0 0 0 2px #fff, inset 0 0 0 3.25px rgba(4,4,6,.9), 0 0 0 1px rgba(4,4,6,.6), 0 14px 46px rgba(244,200,105,.6); }
  .ring { position: absolute; left: 50%; top: 50%; border: 1px solid rgba(255,255,255,.13); border-radius: 50%; transform: translate(-50%, -50%); }
  .wires { position: absolute; inset: 0; }
  .net { position: absolute; width: 56px; height: 56px; margin: -28px 0 0 -28px; display: grid; place-items: center; border: 1.5px solid #fff;
         border-radius: 6px; transform: skewX(-10deg); color: #fff; background: #0d0d12; }
  .net .ic { width: 28px; height: 28px; transform: skewX(10deg); }
  .net b { position: absolute; top: 66px; left: 50%; transform: translateX(-50%) skewX(10deg); font: 600 10px/1 ui-monospace, Menlo, monospace;
           letter-spacing: .14em; text-transform: uppercase; color: #8a8a8f; white-space: nowrap; }
  .net--dim { border-color: #8a8a8f; color: #b4b4b9; }
  .net--gold { border-color: ${GOLD}; color: ${GOLD}; }
  .net--gold b { color: ${GOLD}; }

  .badge { display: inline-grid; place-items: center; width: 52px; height: 46px; }
  .badge > span { width: 42px; height: 42px; display: grid; place-items: center; border: 1.5px solid #fff; border-radius: 5px; transform: skewX(-10deg); color: #fff; }
  .badge .ic { width: 23px; height: 23px; transform: skewX(10deg); }

  .wal { position: relative; overflow: hidden; background-color: #040406; background-image: ${STARS}; background-size: 320px 320px; }
  .wal::before { content: ""; position: absolute; inset: 0; background: radial-gradient(70% 70% at 50% 30%, rgba(244,200,105,.22), transparent 70%); }
  .wal::after { content: ""; position: absolute; left: 0; right: 0; bottom: 0; height: 70px; background: linear-gradient(transparent, #040406); z-index: 2; }
  .crop { position: absolute; overflow: hidden; box-shadow: 0 0 0 1px rgba(255,255,255,.25), 0 30px 70px rgba(0,0,0,.9); background: #fff; }
  .crop--dark { background: #1e1e1e; }
  .crop img { position: absolute; display: block; }
</style>
<div class="row">
  ${STICKERS.map(([id, n]) => `<span class="shot-stk" id="stk-${id}">${sticker(n, 56, id === 'stardust')}</span>`).join('')}
  ${BADGES.map((n) => `<span class="badge" id="badge-${n}"><span>${icon(n)}</span></span>`).join('')}
</div>
<div class="row" style="background:#222">${tile('tile-move', 534, 240)}${tile('tile-move-m', 334, 200)}</div>
<div class="row" style="background:#222">
  <!-- The guide's two tabs, each 824 wide at 2x: the invite's words end near y 965, the wallet's buttons near y 1112. -->
  <div class="wal" id="screen-earn" style="width:534px;height:400px">
    <div class="crop" style="left:22px; top:30px; width:240px; height:${Math.round(980 * 240 / 824)}px; border-radius:16px;">
      <img src="${SHOTS}/stardust-guide-invite-light.png" style="width:240px; left:0; top:0;">
    </div>
    <div class="crop" style="left:272px; top:58px; width:240px; height:${Math.round(1128 * 240 / 824)}px; border-radius:16px;">
      <img src="${SHOTS}/stardust-guide-wallet-light.png" style="width:240px; left:0; top:0;">
    </div>
  </div>
  <div class="wal" id="screen-earn-m" style="width:334px;height:330px">
    <div class="crop" style="left:24px; top:24px; width:286px; height:${Math.round(980 * 286 / 824)}px; border-radius:18px;">
      <img src="${SHOTS}/stardust-guide-invite-light.png" style="width:286px; left:0; top:0;">
    </div>
  </div>
  <!-- The shop from its title to its first row of name effects (y 60..1540 at 2x); nameplates in a members list (x 24..800, y 1286..1760). -->
  <div class="wal" id="screen-shop" style="width:534px;height:400px">
    <div class="crop" style="left:24px; top:28px; width:262px; height:${Math.round(1480 * 262 / 824)}px; border-radius:16px;">
      <img src="${SHOTS}/shop-galaxy-light.png" style="width:262px; left:0; top:${(-60 * 262 / 824).toFixed(1)}px;">
    </div>
    <div class="crop crop--dark" style="left:300px; top:96px; width:212px; height:${Math.round(474 * 212 / 776)}px; border-radius:14px;">
      <img src="${SHOTS}/circle-members-nameplates-dark.png" style="width:${(824 * 212 / 776).toFixed(1)}px; left:${(-24 * 212 / 776).toFixed(1)}px; top:${(-1286 * 212 / 776).toFixed(1)}px;">
    </div>
  </div>
  <div class="wal" id="screen-shop-m" style="width:334px;height:380px">
    <div class="crop" style="left:24px; top:24px; width:286px; height:${Math.round(1480 * 286 / 824)}px; border-radius:18px;">
      <img src="${SHOTS}/shop-galaxy-light.png" style="width:286px; left:0; top:${(-60 * 286 / 824).toFixed(1)}px;">
    </div>
  </div>
</div>`;

(async () => {
  const browser = await chromium.launch();
  const board = path.join(require('os').tmpdir(), 'uplink-email-stardust-board.html');
  fs.writeFileSync(board, html);
  const page = await (await browser.newContext({ viewport: { width: 1200, height: 1000 }, deviceScaleFactor: 2 })).newPage();
  await page.goto('file://' + board, { waitUntil: 'load' });
  // What stands on a card's face keeps a see-through ground; a tile and a screen are whole pictures.
  for (const id of [...STICKERS.map(([id]) => 'stk-' + id), ...BADGES.map((n) => 'badge-' + n)])
    await page.locator('#' + id).screenshot({ path: `${OUT}/${id}.png`, omitBackground: true });
  for (const id of ['tile-move', 'tile-move-m', 'screen-earn', 'screen-earn-m', 'screen-shop', 'screen-shop-m'])
    await page.locator('#' + id).screenshot({ path: `${OUT}/${id}.jpg`, type: 'jpeg', quality: 90 });
  fs.unlinkSync(board);
  await browser.close();
  console.log('drawn into', OUT);
})();
