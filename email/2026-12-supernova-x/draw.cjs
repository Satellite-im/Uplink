// Draws the picture for the post on Operation: Supernova, the Medium article on how Satellite.im became Uplink
// (supernova-x.png, 1600×900, X's 16:9). A look of its own, apart from the Monad, DeltaV and iroh pictures: a star's
// burst drawn in code at the right, warm at its core and violet at its shells, with Satellite.im, the company Uplink was
// once a product of, as the star that went out and Uplink as what formed from it. The figures are the article's, as the Supernova email
// gives them (../2026-12-supernova/plain.txt); icons are the app's own kit. Run from the repository's top:
//
//   PW=<a node_modules folder>/playwright node email/2026-12-supernova-x/draw.cjs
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

// The article's figures.
const FACTS = [
  ['git-branch', '228 of 244', 'commits, rebuilt almost alone'],
  ['users', '700+', 'signed up, $0 on marketing'],
  ['laptop', '5', 'platforms live today'],
  ['code', 'MIT', 'every repository, open'],
];

// Rays of the burst, set once so the picture comes out the same each run.
let seed = 7;
const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const RAYS = Array.from({ length: 64 }, (_, i) => {
  const a = (i / 64) * 360 + rnd() * 4;
  const len = 180 + rnd() * 420;
  const w = 1 + rnd() * 2.2;
  const o = .18 + rnd() * .5;
  return `<i style="transform: rotate(${a.toFixed(1)}deg); width:${len.toFixed(0)}px; height:${w.toFixed(1)}px; opacity:${o.toFixed(2)}"></i>`;
}).join('');
const DEBRIS = Array.from({ length: 90 }, () => {
  const a = rnd() * Math.PI * 2, r = 120 + rnd() * 360, s = 1.5 + rnd() * 3;
  const hue = rnd() < .5 ? '255,190,140' : '190,170,255';
  return `<b style="left:${(Math.cos(a) * r).toFixed(0)}px; top:${(Math.sin(a) * r * .92).toFixed(0)}px; width:${s.toFixed(1)}px; height:${s.toFixed(1)}px; background: rgba(${hue},${(.4 + rnd() * .6).toFixed(2)})"></b>`;
}).join('');

const html = `<!doctype html><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Saira:ital,wght@1,700;1,800;1,900&display=swap" rel="stylesheet">
<style>
  @font-face { font-family: Inter; src: url(${f('site/fonts/InterVariable-latin.ttf')}); font-weight: 100 900; }
  * { box-sizing: border-box; margin: 0; }
  body { width: 1600px; height: 900px; overflow: hidden; background: #050307; color: #fff; font-family: Inter, system-ui, sans-serif; -webkit-font-smoothing: antialiased; }
  #card { position: relative; width: 1600px; height: 900px; overflow: hidden; background-color: #050307;
    background-image:
      radial-gradient(1.4px 1.4px at 23px 41px, #fff 45%, transparent 55%),
      radial-gradient(1.1px 1.1px at 140px 120px, rgba(255,255,255,.7) 45%, transparent 55%),
      radial-gradient(1.3px 1.3px at 230px 60px, rgba(255,255,255,.5) 45%, transparent 55%),
      radial-gradient(1.1px 1.1px at 80px 250px, rgba(255,255,255,.45) 45%, transparent 55%),
      radial-gradient(1.6px 1.6px at 301px 203px, rgba(255,255,255,.85) 45%, transparent 55%),
      radial-gradient(1.1px 1.1px at 190px 290px, rgba(255,255,255,.4) 45%, transparent 55%);
    background-size: 320px 320px; }
  #card > * { position: absolute; z-index: 2; }

  /* The burst: a white-hot core, a warm glow, violet shells thrown outward, rays and debris. */
  .nova { z-index: 1; left: 1260px; top: 420px; width: 0; height: 0; }
  .nova > * { position: absolute; left: 0; top: 0; transform: translate(-50%, -50%); border-radius: 50%; }
  .nova .haze { width: 1500px; height: 1300px; background: radial-gradient(closest-side, rgba(255,120,80,.20), rgba(140,70,255,.16) 45%, transparent 75%); }
  .nova .shell { border-radius: 50%; }
  .nova .s1 { width: 860px; height: 800px; box-shadow: 0 0 0 1.5px rgba(170,140,255,.35), 0 0 80px 10px rgba(120,80,255,.18), inset 0 0 120px rgba(120,80,255,.20); }
  .nova .s2 { width: 600px; height: 560px; box-shadow: 0 0 0 2px rgba(200,170,255,.45), 0 0 60px 8px rgba(150,100,255,.25), inset 0 0 90px rgba(255,120,120,.18);
    -webkit-mask: radial-gradient(closest-side, transparent 80%, #000 100%); background: conic-gradient(from 20deg, rgba(255,160,120,.35), rgba(160,120,255,.15), rgba(255,110,170,.35), rgba(140,110,255,.15), rgba(255,160,120,.35)); }
  .nova .s3 { width: 380px; height: 360px; background: radial-gradient(closest-side, rgba(255,200,150,.55), rgba(255,110,120,.30) 55%, rgba(140,90,255,.10) 85%, transparent 100%); filter: blur(4px); }
  .nova .core { width: 120px; height: 120px; background: radial-gradient(closest-side, #fff 35%, rgba(255,235,210,.9) 55%, rgba(255,170,120,.0) 100%); box-shadow: 0 0 80px 30px rgba(255,200,160,.55), 0 0 200px 80px rgba(255,120,110,.25); }
  .nova .rays { width: 0; height: 0; border-radius: 0; }
  .nova .rays i { position: absolute; left: 0; top: 0; transform-origin: 0 50%; border-radius: 2px;
    background: linear-gradient(90deg, rgba(255,235,215,.95), rgba(255,150,140,.5) 40%, rgba(160,120,255,0)); }
  .nova .debris { width: 0; height: 0; border-radius: 0; transform: none; }
  .nova .debris b { position: absolute; border-radius: 50%; box-shadow: 0 0 6px rgba(255,255,255,.5); }

  /* What went out and what formed. */
  .was { left: 1260px; top: 800px; transform: translateX(-50%); display: flex; align-items: center; gap: 16px; font-size: 17px; font-weight: 600; letter-spacing: .14em; text-transform: uppercase; color: rgba(255,255,255,.55); white-space: nowrap; }
  .was s { text-decoration: none; position: relative; color: rgba(255,255,255,.45); }
  .was s::after { content: ""; position: absolute; left: -4px; right: -4px; top: 50%; height: 1px; background: rgba(255,160,130,.6); }
  .was .arrow { color: #ffb08a; }
  .was strong { color: #fff; }

  .brand { left: 84px; top: 70px; display: flex; align-items: center; gap: 28px; }
  .brand img { height: 74px; display: block; }
  .brand .bar { width: 2px; height: 56px; background: rgba(255,255,255,.28); }
  .brand .med { display: flex; flex-direction: column; gap: 6px; }
  .brand .med b { font-family: Georgia, 'Times New Roman', serif; font-size: 34px; font-weight: 700; letter-spacing: -.01em; }
  .brand .med span { font-size: 15px; font-weight: 600; letter-spacing: .16em; text-transform: uppercase; color: rgba(255,255,255,.55); }

  .eyebrow { left: 86px; top: 222px; display: inline-flex; align-items: center; gap: 12px; padding: 10px 18px 10px 14px; border-radius: 999px;
    background: rgba(255,130,100,.16); box-shadow: inset 0 0 0 1.5px rgba(255,170,140,.55); font-size: 19px; font-weight: 600; letter-spacing: .04em; }
  .eyebrow i { width: 10px; height: 10px; border-radius: 50%; background: #ffb08a; box-shadow: 0 0 12px 3px rgba(255,176,138,.8); }

  h1 { left: 80px; top: 290px; font-family: Saira; font-style: italic; font-weight: 900; font-size: 84px; line-height: 1; letter-spacing: -.01em; }
  h1 span { background: linear-gradient(90deg, #ffd2b8, #ff8f86 45%, #a993ff); -webkit-background-clip: text; color: transparent; padding-right: .08em; }
  .sub { left: 84px; top: 480px; width: 660px; font-size: 24px; line-height: 1.45; color: rgba(255,255,255,.8); }
  .sub b { color: #fff; font-weight: 650; }

  .facts { left: 84px; top: 690px; display: flex; gap: 0; }
  .fact { display: flex; align-items: flex-start; gap: 14px; padding-right: 28px; margin-right: 28px; border-right: 1.5px solid rgba(255,255,255,.12); }
  .fact:last-child { border-right: 0; margin-right: 0; padding-right: 0; }
  .fact .ico { width: 46px; height: 46px; border-radius: 50%; display: grid; place-items: center; background: rgba(255,150,120,.12); box-shadow: inset 0 0 0 1.5px rgba(255,170,140,.4); color: #ffbe9c; flex: none; }
  .fact .ico svg { width: 24px; height: 24px; }
  .fact strong { display: block; font-size: 25px; font-weight: 750; line-height: 1.1; }
  .fact small { display: block; margin-top: 4px; font-size: 15px; color: rgba(255,255,255,.6); max-width: 170px; line-height: 1.3; }

  .go { right: 72px; top: 70px; display: inline-flex; align-items: center; gap: 14px; padding: 14px 16px 14px 22px; border-radius: 16px;
    background: rgba(12,8,16,.72); box-shadow: inset 0 0 0 1.5px rgba(255,255,255,.18), 0 20px 60px rgba(0,0,0,.5); backdrop-filter: blur(10px); font-size: 20px; font-weight: 600; }
  .go small { display: block; font-size: 13px; font-weight: 600; letter-spacing: .16em; text-transform: uppercase; color: rgba(255,255,255,.55); margin-bottom: 3px; }
  .go .arrow { width: 40px; height: 40px; border-radius: 11px; display: grid; place-items: center; background: linear-gradient(135deg, #ff8f86, #8f6bff); font-size: 22px; }
  .foot { left: 84px; bottom: 34px; font-size: 16px; color: rgba(255,255,255,.4); }
</style>
<div id="card">
  <div class="nova"><span class="haze"></span><span class="shell s1"></span><span class="shell s2"></span><span class="rays">${RAYS}</span><span class="shell s3"></span><span class="debris">${DEBRIS}</span><span class="core"></span></div>
  <div class="brand"><img src="${f('site/art/uplink-logo.webp')}" alt=""><span class="bar"></span><span class="med"><b>Medium</b><span>A new story</span></span></div>
  <div class="go"><span><small>Read the story</small>medium.com/uplink-messenger</span><span class="arrow">→</span></div>
  <span class="eyebrow"><i></i>Operation: Supernova</span>
  <h1>When a star dies,<br><span>the next one forms.</span></h1>
  <p class="sub">Satellite.im raised $10.5M in 2022, ran out and went quiet. Uplink was one of its products, and its code kept going. <b>Uplink is what formed from it.</b></p>
  <div class="facts">${FACTS.map(([i, n, t]) => `<div class="fact"><span class="ico">${ic(i)}</span><span><strong>${n}</strong><small>${t}</small></span></div>`).join('')}</div>
  <div class="was"><s>Satellite.im, 2022</s><span class="arrow">→</span><strong>Uplink, today</strong></div>
</div>`;

(async () => {
  const browser = await chromium.launch(process.env.PW_CHANNEL ? { channel: process.env.PW_CHANNEL } : {});
  const page = await browser.newPage({ viewport: { width: 1600, height: 900 }, deviceScaleFactor: 1.5 });
  const tmp = path.join(__dirname, '.draw.html');
  fs.writeFileSync(tmp, html);
  await page.goto('file://' + tmp);
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(400);
  await page.locator('#card').screenshot({ path: path.join(__dirname, 'supernova-x.png') });
  fs.unlinkSync(tmp);
  await browser.close();
})();
