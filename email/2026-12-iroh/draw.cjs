// Draws the picture for the post on how Uplink uses iroh (iroh-x.png, 1600×900, X's 16:9). A look of its own, apart
// from the Monad and DeltaV pictures (Matt, 2026-12-11: "mix it up a bit ... use better iconography and make the
// headers smaller and more iroh related"): a blueprint grid with a teal accent, a smaller headline, and a drawing of
// what iroh does for Uplink, two devices joined by a hole-punched QUIC link with the relay's link helper beneath for
// when a router won't open. The facts are the technical book's (docs-src/book-tech/chapters/34-other-routes-vpn.md,
// Direct); icons are the app's own kit. iroh has no logo here, so its name is set as words. Run from the top:
//
//   PW=<a node_modules folder>/playwright node email/2026-12-iroh/draw.cjs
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
  return `<svg viewBox="0 0 256 256" fill="currentColor"><path d="${m[1]}" opacity=".25"/><path d="${m[2]}"/></svg>`;
};

// How the Direct route uses iroh (the book's chapter 34).
const POINTS = [
  ['key-round', 'Dialled by key', 'A device is found by its public key, never an address book.'],
  ['route', 'Hole punched', 'QUIC straight through routers, wherever they allow it.'],
  ['eye-off', 'Nothing public', 'No DNS, no DHT. Only friends hear where you are.'],
  ['shield-check', 'Proved streams', 'Both ends prove their account before a byte moves.'],
];

const html = `<!doctype html><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Saira:ital,wght@1,700;1,800;1,900&display=swap" rel="stylesheet">
<style>
  @font-face { font-family: Inter; src: url(${f('site/fonts/InterVariable-latin.ttf')}); font-weight: 100 900; }
  * { box-sizing: border-box; margin: 0; }
  :root { --t: #3ee6c4; --tt: rgba(62,230,196,.16); }
  body { width: 1600px; height: 900px; overflow: hidden; background: #05080a; color: #fff; font-family: Inter, system-ui, sans-serif; -webkit-font-smoothing: antialiased; }
  #card { position: relative; width: 1600px; height: 900px; overflow: hidden; background-color: #05080a;
    background-image: radial-gradient(circle at 1px 1px, rgba(255,255,255,.10) 1.2px, transparent 1.6px); background-size: 32px 32px; }
  #card::before { content: ""; position: absolute; inset: 0;
    background: radial-gradient(45% 55% at 72% 38%, rgba(62,230,196,.13), transparent 70%), radial-gradient(50% 50% at 0% 100%, rgba(110,84,255,.16), transparent 70%),
      linear-gradient(90deg, #05080a 0%, rgba(5,8,10,.6) 38%, transparent 60%); }
  #card > * { position: absolute; z-index: 1; }
  .mono { font-family: "SF Mono", Menlo, monospace; }

  .brand { left: 80px; top: 64px; display: flex; align-items: center; gap: 24px; }
  .brand img { height: 60px; display: block; }
  .brand .bar { width: 2px; height: 46px; background: rgba(255,255,255,.25); }
  .brand b { font-family: Saira; font-style: italic; font-weight: 900; font-size: 44px; line-height: .9; }
  .brand small { display: block; margin-top: 4px; font-size: 15px; font-weight: 600; color: rgba(255,255,255,.55); letter-spacing: .04em; }
  .tag { right: 80px; top: 78px; display: inline-flex; align-items: center; gap: 10px; padding: 9px 16px 9px 12px; border-radius: 10px; font-size: 17px; font-weight: 600;
    color: var(--t); background: var(--tt); box-shadow: inset 0 0 0 1.5px rgba(62,230,196,.45); }
  .tag i { width: 8px; height: 8px; border-radius: 50%; background: var(--t); box-shadow: 0 0 10px 2px rgba(62,230,196,.8); }

  h1 { left: 80px; top: 214px; font-family: Saira; font-style: italic; font-weight: 900; font-size: 68px; line-height: 1; letter-spacing: -.005em; }
  h1 span { color: var(--t); }
  .sub { left: 82px; top: 374px; width: 560px; font-size: 22px; line-height: 1.5; color: rgba(255,255,255,.75); }
  .sub b { color: #fff; font-weight: 600; }

  /* The drawing. */
  .dev { width: 230px; padding: 18px 18px 16px; border-radius: 18px; background: rgba(12,18,20,.85); box-shadow: inset 0 0 0 1.5px rgba(255,255,255,.14), 0 20px 50px rgba(0,0,0,.45); }
  .dev .ico { width: 50px; height: 50px; border-radius: 14px; display: grid; place-items: center; color: var(--t); background: var(--tt); box-shadow: inset 0 0 0 1.5px rgba(62,230,196,.4); }
  .dev .ico svg { width: 30px; height: 30px; }
  .dev b { display: block; margin-top: 12px; font-size: 19px; }
  .dev .mono { display: block; margin-top: 4px; font-size: 13.5px; color: rgba(255,255,255,.55); }
  .d1 { left: 760px; top: 238px; } .d2 { left: 1290px; top: 238px; }
  .nat { width: 64px; text-align: center; font-size: 12px; font-weight: 700; letter-spacing: .14em; color: rgba(255,255,255,.5); }
  .nat svg { display: block; margin: 0 auto 6px; }
  .n1 { left: 1033px; top: 224px; } .n2 { left: 1183px; top: 224px; }
  .quic { left: 990px; top: 196px; width: 300px; text-align: center; font-size: 15px; font-weight: 700; letter-spacing: .12em; text-transform: uppercase; color: var(--t); }
  .helper { left: 1000px; top: 486px; width: 290px; display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-radius: 14px;
    background: rgba(110,84,255,.14); box-shadow: inset 0 0 0 1.5px rgba(160,140,255,.45); }
  .helper .ico { width: 38px; height: 38px; flex: none; border-radius: 10px; display: grid; place-items: center; color: #c8bcff; background: rgba(110,84,255,.25); }
  .helper .ico svg { width: 24px; height: 24px; }
  .helper b { display: block; font-size: 16px; } .helper span { font-size: 13.5px; color: rgba(255,255,255,.6); }

  .points { left: 80px; right: 80px; top: 640px; display: grid; grid-template-columns: repeat(4, 1fr); gap: 0; border-top: 1.5px solid rgba(255,255,255,.12); padding-top: 30px; }
  .pt { display: flex; gap: 16px; padding-right: 26px; }
  .pt + .pt { padding-left: 26px; border-left: 1.5px solid rgba(255,255,255,.08); }
  .pt .ico { width: 54px; height: 54px; flex: none; border-radius: 50%; display: grid; place-items: center; color: var(--t); background: var(--tt); box-shadow: inset 0 0 0 1.5px rgba(62,230,196,.35); }
  .pt .ico svg { width: 30px; height: 30px; }
  .pt b { display: block; font-size: 20px; margin: 2px 0 6px; }
  .pt p { font-size: 15.5px; line-height: 1.45; color: rgba(255,255,255,.62); }

  .foot { left: 80px; right: 80px; bottom: 36px; display: flex; justify-content: space-between; font-size: 17px; color: rgba(255,255,255,.5); }
  .foot b { color: #fff; font-weight: 600; }
</style>
<div id="card">
  <div class="brand"><img src="${f('site/art/uplink-logo.webp')}" alt=""><span class="bar"></span><span><b>iroh</b><small>by n0.computer</small></span></div>
  <span class="tag"><i></i>How Uplink uses iroh</span>

  <h1>Dial a key,<br><span>not a server.</span></h1>
  <p class="sub">Uplink's <b>Direct</b> route runs on iroh: your messages go straight to a friend's device over QUIC, beside the relay, and no one is told where you are.</p>

  <svg style="left:0;top:0;z-index:0" width="1600" height="900" viewBox="0 0 1600 900">
    <defs><linearGradient id="g" x1="0" x2="1"><stop offset="0" stop-color="#3ee6c4" stop-opacity=".2"/><stop offset=".5" stop-color="#3ee6c4"/><stop offset="1" stop-color="#3ee6c4" stop-opacity=".2"/></linearGradient></defs>
    <path d="M990 300 C 1070 226, 1210 226, 1290 300" fill="none" stroke="url(#g)" stroke-width="4"/>
    <path d="M990 300 C 1070 226, 1210 226, 1290 300" fill="none" stroke="#3ee6c4" stroke-width="12" stroke-opacity=".12"/>
    <circle cx="1140" cy="245" r="6" fill="#3ee6c4"/><circle cx="1140" cy="245" r="14" fill="#3ee6c4" fill-opacity=".18"/>
    <path d="M875 372 C 875 470, 960 520, 1000 522" fill="none" stroke="#a08cff" stroke-width="2.5" stroke-dasharray="7 8" stroke-opacity=".75"/>
    <path d="M1405 372 C 1405 470, 1330 520, 1290 522" fill="none" stroke="#a08cff" stroke-width="2.5" stroke-dasharray="7 8" stroke-opacity=".75"/>
  </svg>
  <div class="quic">QUIC · hole-punched</div>
  <div class="dev d1"><span class="ico">${ic('smartphone')}</span><b>Your phone</b><span class="mono">node 7f3a…c21e</span></div>
  <div class="dev d2"><span class="ico">${ic('laptop')}</span><b>A friend's laptop</b><span class="mono">node b91d…04fa</span></div>
  <div class="nat n1"><svg width="22" height="64"><rect x="8" y="0" width="6" height="24" rx="2" fill="rgba(255,255,255,.35)"/><rect x="8" y="40" width="6" height="24" rx="2" fill="rgba(255,255,255,.35)"/></svg>Router</div>
  <div class="nat n2"><svg width="22" height="64"><rect x="8" y="0" width="6" height="24" rx="2" fill="rgba(255,255,255,.35)"/><rect x="8" y="40" width="6" height="24" rx="2" fill="rgba(255,255,255,.35)"/></svg>Router</div>
  <div class="helper"><span class="ico">${ic('route')}</span><span><b>Link helper</b><span>Run by our relays, only if a router won't open</span></span></div>

  <div class="points">${POINTS.map(([i, t, d]) => `<div class="pt"><span class="ico">${ic(i)}</span><div><b>${t}</b><p>${d}</p></div></div>`).join('')}</div>
  <div class="foot"><span>Open-source Rust core · beside Tor and post-quantum keys</span><b>uplinkmessenger.com/docs/under_the_hood</b></div>
</div>`;

(async () => {
  const browser = await chromium.launch(process.env.PW_CHANNEL ? { channel: process.env.PW_CHANNEL } : {});
  const page = await browser.newPage({ viewport: { width: 1600, height: 900 }, deviceScaleFactor: 1.5 });
  const tmp = path.join(__dirname, '.draw.html');
  fs.writeFileSync(tmp, html);
  await page.goto('file://' + tmp);
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(400);
  await page.locator('#card').screenshot({ path: path.join(__dirname, 'iroh-x.png') });
  fs.unlinkSync(tmp);
  await browser.close();
})();
