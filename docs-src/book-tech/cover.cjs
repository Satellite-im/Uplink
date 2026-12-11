// Draws the cover of "Uplink: Under the Hood" (cover.jpg, 1264x1680, a Kindle Colorsoft's 3:4, as the guide's is) in the
// site's look: deep space, Saira italic, Uplink's logo, and the app's icon kit (packages/uplink_icons, Phosphor's
// duotone under Lucide's names) for what the book opens up. No generated artwork. Run from the app repository's top
// (this folder is the docs submodule, so the logo and the kit are read from the app around it):
//
//   PW=<a node_modules folder>/playwright PW_CHANNEL=chrome node docs-src/book-tech/cover.cjs
//
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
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

// The seven parts, as the book has them.
const PARTS = [
  ['layout-grid', 'The shape of Uplink'],
  ['shield-check', 'How security works'],
  ['route', 'How data travels'],
  ['network', 'The relays'],
  ['code', 'The SDK'],
  ['link', 'On Monad'],
  ['puzzle', 'Extending Uplink'],
];

const W = 1264, H = 1680;
const html = `<!doctype html><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Saira:ital,wght@1,700;1,800;1,900&display=swap" rel="stylesheet">
<style>
  @font-face { font-family: Inter; src: url(${f('site/fonts/InterVariable-latin.ttf')}); font-weight: 100 900; }
  * { box-sizing: border-box; margin: 0; }
  body { width: ${W}px; height: ${H}px; overflow: hidden; background: #040406; color: #fff; font-family: Inter, system-ui, sans-serif; -webkit-font-smoothing: antialiased; }
  #card { position: relative; width: ${W}px; height: ${H}px; overflow: hidden; padding: 120px 104px 110px; display: flex; flex-direction: column;
    background-color: #040406;
    background-image:
      radial-gradient(60% 40% at 85% 8%, rgba(120,140,255,.22), transparent 70%),
      radial-gradient(55% 35% at 0% 100%, rgba(47,214,150,.14), transparent 70%),
      radial-gradient(1.6px 1.6px at 23px 41px, #fff 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 140px 120px, rgba(255,255,255,.8) 45%, transparent 55%),
      radial-gradient(1.4px 1.4px at 230px 60px, rgba(255,255,255,.6) 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 80px 250px, rgba(255,255,255,.5) 45%, transparent 55%),
      radial-gradient(1.8px 1.8px at 301px 203px, #fff 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 190px 290px, rgba(255,255,255,.45) 45%, transparent 55%);
    background-size: 100% 100%, 100% 100%, 320px 320px, 320px 320px, 320px 320px, 320px 320px, 320px 320px, 320px 320px; }
  /* A grid of faint lines, a blueprint's, fading down the page. */
  #grid { position: absolute; inset: 0; pointer-events: none; opacity: .5;
    background-image: linear-gradient(rgba(255,255,255,.06) 1px, transparent 1px), linear-gradient(90deg, rgba(255,255,255,.06) 1px, transparent 1px);
    background-size: 64px 64px; -webkit-mask-image: linear-gradient(180deg, #000 0%, transparent 75%); }
  .logo { position: relative; height: 150px; width: auto; align-self: flex-start; }
  .kicker { position: relative; margin-top: 90px; font: italic 800 30px/1 Saira, sans-serif; letter-spacing: .3em; text-transform: uppercase; color: rgba(255,255,255,.6); display: flex; align-items: center; gap: 18px; }
  .kicker i { width: 6px; height: 34px; background: #fff; transform: skewX(-14deg); }
  h1 { position: relative; margin-top: 34px; font: italic 900 168px/.9 Saira, sans-serif; text-transform: uppercase; letter-spacing: -.01em; }
  h1 em { display: block; font-style: italic; color: transparent; -webkit-text-stroke: 3.5px #fff; }
  .sub { position: relative; margin-top: 44px; max-width: 900px; font-size: 38px; line-height: 1.35; color: rgba(255,255,255,.74); }
  .parts { position: relative; margin-top: auto; display: grid; grid-template-columns: repeat(2, 1fr); gap: 16px; }
  .part { display: flex; align-items: center; gap: 18px; padding: 15px 20px; border-radius: 22px; background: linear-gradient(180deg, rgba(255,255,255,.07), rgba(255,255,255,.03)); box-shadow: inset 0 0 0 2px rgba(255,255,255,.13); }
  .part .ic { flex: none; width: 66px; height: 66px; border-radius: 18px; display: grid; place-items: center; background: rgba(255,255,255,.1); box-shadow: inset 0 0 0 2px rgba(255,255,255,.22); }
  .part .ic svg { width: 38px; height: 38px; }
  .part:last-child { grid-column: span 2; }
  .part b { font: italic 800 25px/1.08 Saira, sans-serif; text-transform: uppercase; }
  .by { position: relative; margin-top: 64px; display: flex; justify-content: space-between; align-items: baseline; font: italic 800 34px/1 Saira, sans-serif; text-transform: uppercase; letter-spacing: .06em; }
  .by span { font: 500 26px/1 Inter, sans-serif; text-transform: none; letter-spacing: 0; color: rgba(255,255,255,.55); }
</style>
<div id="card">
  <div id="grid"></div>
  <img class="logo" src="${f('site/art/uplink-logo.webp')}" alt="">
  <div class="kicker"><i></i>The technical book</div>
  <h1>Under<em>the hood.</em></h1>
  <p class="sub">How Uplink is built: its security, how data travels, the relays, the SDK and the chain.</p>
  <div class="parts">${PARTS.map(([i, t]) => `<div class="part"><span class="ic">${ic(i)}</span><b>${t}</b></div>`).join('')}</div>
  <div class="by">Matt Wisniewski<span>uplinkmessenger.com</span></div>
</div>`;

(async () => {
  const page_ = path.join(__dirname, '.cover.html');
  fs.writeFileSync(page_, html);
  const browser = await chromium.launch(process.env.PW_CHANNEL ? { channel: process.env.PW_CHANNEL } : {});
  const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
  await page.goto('file://' + page_);
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(400);
  const png = path.join(__dirname, '.cover.png');
  await page.locator('#card').screenshot({ path: png });
  await browser.close();
  fs.unlinkSync(page_);
  execFileSync('sips', ['-s', 'format', 'jpeg', '-s', 'formatOptions', '86', png, '--out', path.join(__dirname, 'cover.jpg')], { stdio: 'ignore' });
  fs.unlinkSync(png);
  console.log('cover.jpg');
})();
