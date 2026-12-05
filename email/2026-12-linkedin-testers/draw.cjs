// Draws the LinkedIn picture for the Testers call (linkedin-testers.png, 1200×1200) in the site's look: deep space,
// Saira italic, the site's logo (site/art/uplink-logo.webp), and the app's real screens from the tests
// (test/shots/mac-4-conversations-dark.png, circle-welcome-greet-phone-dark.png, alpha-invite-phone-dark.png). No
// generated artwork. Run from the repository's top:
//
//   PW=<a node_modules folder>/playwright node email/2026-12-linkedin-testers/draw.cjs
//
const fs = require('fs');
const path = require('path');
const { chromium } = require(process.env.PW || 'playwright');
const ROOT = path.resolve(__dirname, '../..');
const f = (p) => `file://${ROOT}/${p}`;

// The kit's users icon (lib/art/lucide.g.dart), duotone, as the banner in the app has it.
const kit = fs.readFileSync(`${ROOT}/lib/art/lucide.g.dart`, 'utf8');
const ic = (name) => {
  const m = kit.match(new RegExp(`LucideIcon\\.phosphor\\('${name}',\\s*'([^']*)',\\s*'([^']*)'\\)`));
  if (!m) throw new Error('no icon ' + name);
  return `<svg viewBox="0 0 256 256" fill="currentColor"><path d="${m[1]}" opacity=".2"/><path d="${m[2]}"/></svg>`;
};

const html = `<!doctype html><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Saira:ital,wght@1,700;1,800;1,900&display=swap" rel="stylesheet">
<style>
  @font-face { font-family: Inter; src: url(${f('site/fonts/InterVariable-latin.ttf')}); font-weight: 100 900; }
  * { box-sizing: border-box; margin: 0; }
  body { width: 1200px; height: 1200px; overflow: hidden; background: #040406; color: #fff; font-family: Inter, system-ui, sans-serif; -webkit-font-smoothing: antialiased; }
  #card { position: relative; width: 1200px; height: 1200px; overflow: hidden;
    background-color: #040406;
    background-image:
      radial-gradient(1.6px 1.6px at 23px 41px, #fff 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 140px 120px, rgba(255,255,255,.8) 45%, transparent 55%),
      radial-gradient(1.4px 1.4px at 230px 60px, rgba(255,255,255,.6) 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 80px 250px, rgba(255,255,255,.5) 45%, transparent 55%),
      radial-gradient(1.8px 1.8px at 301px 203px, #fff 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 190px 290px, rgba(255,255,255,.45) 45%, transparent 55%),
      radial-gradient(1.2px 1.2px at 265px 140px, rgba(255,255,255,.6) 45%, transparent 55%);
    background-size: 320px 320px; }
  #card::before { content: ""; position: absolute; inset: 0; background: radial-gradient(60% 45% at 50% 62%, rgba(120,140,255,.16), transparent 70%), radial-gradient(80% 40% at 20% 0%, rgba(255,255,255,.08), transparent 70%); }

  .top { position: absolute; left: 72px; right: 72px; top: 64px; display: flex; align-items: center; justify-content: space-between; }
  .top img { width: 150px; }
  .kicker { display: inline-flex; align-items: center; gap: 14px; font-family: Saira; font-weight: 700; font-style: italic; font-size: 20px; letter-spacing: .18em; text-transform: uppercase; color: rgba(255,255,255,.74); }
  .kicker::before { content: ""; width: 4px; height: 26px; background: #fff; clip-path: polygon(50% 0, 100% 100%, 0 100%); transform: rotate(14deg); }

  h1 { position: absolute; left: 72px; right: 72px; top: 210px; font-family: Saira; font-style: italic; font-weight: 900; text-transform: uppercase; font-size: 96px; line-height: .98; letter-spacing: -.005em; }
  h1 em { color: transparent; -webkit-text-stroke: 2.5px #fff; paint-order: stroke fill; }

  .mac { position: absolute; left: 72px; top: 470px; width: 820px; border-radius: 14px; overflow: hidden; box-shadow: 0 0 0 1.5px rgba(255,255,255,.2), 0 40px 90px rgba(0,0,0,.9); }
  .mac .bar { height: 30px; background: #111; display: flex; gap: 8px; align-items: center; padding-left: 14px; border-bottom: 1px solid rgba(255,255,255,.08); }
  .mac .bar i { width: 11px; height: 11px; border-radius: 50%; background: #3a3a3e; }
  .mac img { display: block; width: 100%; }

  .phone { position: absolute; right: 72px; top: 560px; width: 300px; height: 420px; border-radius: 44px; padding: 10px; background: #0c0c0e; box-shadow: 0 0 0 1.5px rgba(255,255,255,.25), 0 40px 90px rgba(0,0,0,.95); }
  .phone .screen { width: 100%; height: 100%; border-radius: 35px; overflow: hidden; background: #000 url(${f('test/shots/circle-welcome-greet-phone-dark.png')}) center bottom / 100% auto no-repeat; }

  .toast { position: absolute; left: 300px; top: 440px; width: 560px; border-radius: 22px; overflow: hidden; box-shadow: 0 0 0 1.5px rgba(255,255,255,.22), 0 24px 60px rgba(0,0,0,.85); transform: rotate(-2.5deg); }
  .toast div { height: 110px; background: url(${f('test/shots/alpha-invite-phone-dark.png')}) 0 -40px / 100% auto no-repeat; }

  .cta { position: absolute; left: 0; right: 0; bottom: 0; height: 132px; display: flex; align-items: center; justify-content: space-between; padding: 0 72px; background: linear-gradient(transparent, rgba(4,4,6,.92) 30%); }
  .cta .pill { display: inline-flex; align-items: center; gap: 14px; background: #fff; color: #050507; border-radius: 999px; padding: 18px 34px 18px 26px; font-family: Saira; font-style: italic; font-weight: 800; font-size: 30px; text-transform: uppercase; letter-spacing: .02em; transform: skewX(-6deg); }
  .cta .pill svg { width: 34px; height: 34px; }
  .cta .url { font-size: 30px; font-weight: 600; color: rgba(255,255,255,.9); letter-spacing: .01em; }
  .cta .url b { color: #fff; }
</style>
<div id="card">
  <div class="top"><img src="${f('site/art/uplink-logo.webp')}" alt=""><span class="kicker">Public alpha · Testers wanted</span></div>
  <h1>Break it<br>before it <em>ships.</em></h1>
  <div class="mac"><div class="bar"><i></i><i></i><i></i></div><img src="${f('test/shots/mac-4-conversations-dark.png')}"></div>
  <div class="phone"><div class="screen"></div></div>
  <div class="toast"><div></div></div>
  <div class="cta"><span class="pill">${ic('users')}Join the testers</span><span class="url">satellite.im<b>/docs/alpha</b></span></div>
</div>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1200, height: 1200 }, deviceScaleFactor: 1.5 });
  const tmp = path.join(__dirname, '.draw.html');
  fs.writeFileSync(tmp, html);
  await page.goto('file://' + tmp);
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(400);
  await page.locator('#card').screenshot({ path: path.join(__dirname, 'linkedin-testers.png') });
  fs.unlinkSync(tmp);
  await browser.close();
})();
