// Draws the pictures of the DeltaV email into img/ (Matt, 2026-12-11: an email "styled like our recent tweets on X
// pushing people to https://deltav.monad.xyz/startup/uplink", linking the X post and the Operation: Supernova article).
//
//   - hero.jpg: the DeltaV post's own picture (../2026-12-deltav/deltav-x.png), as posted on X, made small for mail.
//   - badge-*.png and small-check.png: the app's own icon kit (packages/uplink_icons, Phosphor's duotone under Lucide's
//     names) as the site's outlined, forward-leaning badges, in the DeltaV picture's violet. No generated artwork.
//   - logo.png is copied from ../2026-12-stardust/img/logo.png.
//
// Run from the repository's top:
//
//   PW=<a node_modules folder>/playwright node email/2026-12-supernova/draw.cjs
//
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { chromium } = require(process.env.PW || 'playwright');
const ROOT = path.resolve(__dirname, '../..'), OUT = path.join(__dirname, 'img');
fs.mkdirSync(OUT, { recursive: true });

const icons = {};
for (const f of ['packages/uplink_icons/lib/lucide.g.dart', 'packages/uplink_icons/lib/lucide_more.dart'])
  for (const m of fs.readFileSync(`${ROOT}/${f}`, 'utf8').matchAll(/LucideIcon\.phosphor\('([a-z0-9-]+)',\s*'([^']*)',\s*'([^']*)'\)/g))
    icons[m[1]] = { wash: m[2], line: m[3] };
const icon = (name) => {
  const i = icons[name]; if (!i) throw new Error('no icon ' + name);
  return `<svg class="ic" viewBox="0 0 256 256"><path d="${i.wash}" opacity=".25"/><path d="${i.line}"/></svg>`;
};

const VIOLET = '#a78bfa';
// The steps to back Uplink on DeltaV and on X, and what is coming next.
const BADGES = ['bell', 'sparkles', 'repeat', 'book-open', 'users', 'shield-check', 'rocket', 'code'];

const html = `<!doctype html><meta charset="utf-8">
<style>
  body { margin: 0; background: transparent; }
  .row { display: flex; flex-wrap: wrap; gap: 40px; padding: 40px; }
  .ic { display: block; fill: currentColor; }
  .badge { display: inline-grid; place-items: center; width: 52px; height: 46px; }
  .badge > span { width: 42px; height: 42px; display: grid; place-items: center; border: 1.5px solid ${VIOLET}; border-radius: 5px;
                  transform: skewX(-10deg); color: ${VIOLET}; background: rgba(139,92,246,.12); }
  .badge .ic { width: 23px; height: 23px; transform: skewX(10deg); }
  .small { display: inline-grid; place-items: center; width: 22px; height: 22px; color: ${VIOLET}; }
  .small .ic { width: 20px; height: 20px; }
</style>
<div class="row">
  ${BADGES.map((n) => `<span class="badge" id="badge-${n}"><span>${icon(n)}</span></span>`).join('')}
  <span class="small" id="small-check">${icon('circle-check')}</span>
</div>`;

(async () => {
  const browser = await chromium.launch();
  const board = path.join(require('os').tmpdir(), 'uplink-email-supernova-board.html');
  fs.writeFileSync(board, html);
  const page = await (await browser.newContext({ viewport: { width: 900, height: 400 }, deviceScaleFactor: 2 })).newPage();
  await page.goto('file://' + board, { waitUntil: 'load' });
  for (const id of [...BADGES.map((n) => 'badge-' + n), 'small-check'])
    await page.locator('#' + id).screenshot({ path: `${OUT}/${id}.png`, omitBackground: true });
  fs.unlinkSync(board);
  await browser.close();
  // The post's picture at twice the email's 568 px width, as a JPEG.
  execFileSync('sips', ['-s', 'format', 'jpeg', '-s', 'formatOptions', '85', '-Z', '1136', path.join(__dirname, '../2026-12-deltav/deltav-x.png'), '--out', `${OUT}/hero.jpg`], { stdio: 'ignore' });
  fs.copyFileSync(path.join(__dirname, '../2026-12-stardust/img/logo.png'), `${OUT}/logo.png`);
  console.log('drawn into', OUT);
})();
