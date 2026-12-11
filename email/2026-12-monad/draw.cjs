// Draws the picture for the Built on Monad announcement on X (monad-x.png, 1600×900, X's 16:9) in the site's look:
// deep space, Saira italic, Uplink's logo (site/art/uplink-logo.webp) beside Monad's own full logo, and the app's icon
// kit (packages/uplink_icons, Phosphor's duotone under Lucide's names) for what runs on Monad. No generated artwork.
//
// Monad's logo is its brand kit's "Full Logo Inverted" (monad.xyz/brand-and-media-kit), kept as monad-logo.svg beside
// this file and out of git (.gitignore): it is Monad's, used as given, never recoloured, with the mark's width clear
// around it, as the kit asks. Run from the repository's top:
//
//   PW=<a node_modules folder>/playwright node email/2026-12-monad/draw.cjs
//
const fs = require('fs');
const path = require('path');
const { chromium } = require(process.env.PW || 'playwright');
const ROOT = path.resolve(__dirname, '../..');
const f = (p) => `file://${ROOT}/${p}`;

const kit = ['packages/uplink_icons/lib/lucide.g.dart', 'packages/uplink_icons/lib/lucide_more.dart']
  .filter((p) => fs.existsSync(`${ROOT}/${p}`)).map((p) => fs.readFileSync(`${ROOT}/${p}`, 'utf8')).join('\n');
const ic = (name) => {
  const m = kit.match(new RegExp(`LucideIcon\\.phosphor\\('${name}',\\s*'([^']*)',\\s*'([^']*)'\\)`));
  if (!m) throw new Error('no icon ' + name);
  return `<svg viewBox="0 0 256 256" fill="currentColor"><path d="${m[1]}" opacity=".22"/><path d="${m[2]}"/></svg>`;
};
const monad = fs.readFileSync(path.join(__dirname, 'monad-logo.svg'), 'utf8');

// What runs on Monad in Uplink today (site/index.html #monad, docs/onchain_usernames.md).
const TILES = [
  ['badge-check', 'Verified usernames', 'Every username is a record on Monad that anyone can check.'],
  ['send', 'Payments', 'Send MON and USDC to friends from the chat.'],
  ['sparkles', 'Stardust', 'Our token, earned in the app. We cover the gas.'],
  ['crown', 'Paid Communities via Circles', 'Charge for a circle, paid out on-chain.'],
  ['wallet', 'Built-in wallet', 'Made from your account. Nothing to install.'],
  ['shield-check', 'VPN data', 'Bought with Stardust, signed by your wallet.'],
];

const html = `<!doctype html><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Saira:ital,wght@1,700;1,800;1,900&display=swap" rel="stylesheet">
<style>
  @font-face { font-family: Inter; src: url(${f('site/fonts/InterVariable-latin.ttf')}); font-weight: 100 900; }
  * { box-sizing: border-box; margin: 0; }
  body { width: 1600px; height: 900px; overflow: hidden; background: #040406; color: #fff; font-family: Inter, system-ui, sans-serif; -webkit-font-smoothing: antialiased; }
  #card { position: relative; width: 1600px; height: 900px; overflow: hidden; background-color: #040406;
    background-image:
      radial-gradient(1.6px 1.6px at 23px 41px, #fff 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 140px 120px, rgba(255,255,255,.8) 45%, transparent 55%),
      radial-gradient(1.4px 1.4px at 230px 60px, rgba(255,255,255,.6) 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 80px 250px, rgba(255,255,255,.5) 45%, transparent 55%),
      radial-gradient(1.8px 1.8px at 301px 203px, #fff 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 190px 290px, rgba(255,255,255,.45) 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 265px 140px, rgba(255,255,255,.6) 45%, transparent 55%);
    background-size: 320px 320px; }
  #card::before { content: ""; position: absolute; inset: 0;
    background: radial-gradient(48% 60% at 88% 18%, rgba(110,84,255,.30), transparent 70%), radial-gradient(60% 50% at 10% 100%, rgba(110,84,255,.14), transparent 70%); }

  .logos { position: absolute; left: 80px; top: 64px; display: flex; align-items: center; gap: 56px; }
  .logos img { height: 92px; display: block; }
  .logos .x { font-family: Saira; font-style: italic; font-weight: 700; font-size: 44px; color: rgba(255,255,255,.5); }
  .logos .monad svg { height: 54px; width: auto; display: block; }
  .kicker { position: absolute; right: 80px; top: 96px; display: inline-flex; align-items: center; gap: 12px; font-family: Saira; font-weight: 700; font-style: italic; font-size: 20px; letter-spacing: .18em; text-transform: uppercase; color: rgba(255,255,255,.78); }
  .kicker i { width: 10px; height: 10px; border-radius: 50%; background: #6E54FF; box-shadow: 0 0 0 5px rgba(110,84,255,.25); }

  h1 { position: absolute; left: 80px; top: 192px; font-family: Saira; font-style: italic; font-weight: 900; text-transform: uppercase; font-size: 116px; line-height: .96; letter-spacing: -.005em; }
  h1 em { color: transparent; -webkit-text-stroke: 2.5px #fff; paint-order: stroke fill; }
  .sub { position: absolute; left: 82px; top: 432px; width: 900px; font-size: 27px; line-height: 1.4; color: rgba(255,255,255,.78); }

  .tiles { position: absolute; left: 80px; right: 80px; bottom: 112px; display: grid; grid-template-columns: repeat(6, 1fr); gap: 18px; }
  .tile { border-radius: 20px; padding: 22px 20px 22px; background: linear-gradient(180deg, rgba(255,255,255,.07), rgba(255,255,255,.03)); box-shadow: inset 0 0 0 1.5px rgba(255,255,255,.14); display: flex; flex-direction: column; gap: 12px; }
  .tile .ic { width: 58px; height: 58px; border-radius: 16px; display: grid; place-items: center; color: #fff; background: rgba(110,84,255,.32); box-shadow: inset 0 0 0 1.5px rgba(160,140,255,.55); }
  .tile .ic svg { width: 34px; height: 34px; }
  .tile b { font-family: Saira; font-style: italic; font-weight: 800; font-size: 23px; line-height: 1.05; text-transform: uppercase; }
  .tile p { font-size: 16.5px; line-height: 1.38; color: rgba(255,255,255,.7); }

  .foot { position: absolute; left: 80px; right: 80px; bottom: 42px; display: flex; justify-content: space-between; align-items: center; font-size: 22px; color: rgba(255,255,255,.62); }
  .foot b { color: #fff; font-weight: 600; }
</style>
<div id="card">
  <div class="logos"><img src="${f('site/art/uplink-logo.webp')}" alt=""><span class="x">×</span><span class="monad">${monad}</span></div>
  <span class="kicker"><i></i>Live on Monad testnet</span>
  <h1>Uplink is built<br>on <em>Monad.</em></h1>
  <p class="sub">Private messaging, with usernames, payments and our own token on a chain that settles in about a second.</p>
  <div class="tiles">${TILES.map(([i, t, d]) => `<div class="tile"><span class="ic">${ic(i)}</span><b>${t}</b><p>${d}</p></div>`).join('')}</div>
  <div class="foot"><span>Sealed end to end · Open source · Android, Mac, Windows, Linux</span><b>uplinkmessenger.com</b></div>
</div>`;

(async () => {
  const browser = await chromium.launch(process.env.PW_CHANNEL ? { channel: process.env.PW_CHANNEL } : {});
  const page = await browser.newPage({ viewport: { width: 1600, height: 900 }, deviceScaleFactor: 1.5 });
  const tmp = path.join(__dirname, '.draw.html');
  fs.writeFileSync(tmp, html);
  await page.goto('file://' + tmp);
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(400);
  await page.locator('#card').screenshot({ path: path.join(__dirname, 'monad-x.png') });
  fs.unlinkSync(tmp);
  await browser.close();
})();
