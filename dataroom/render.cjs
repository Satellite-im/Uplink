// Prints the data room's pages to PDF (pdf/) and, with --png, each page of each to png/ for checking.
//   PW=<path to playwright> node dataroom/render.cjs [--png]
// Saira comes from Google Fonts, so this needs the network; Inter is in img/.
const path = require('path');
const fs = require('fs');
const { chromium } = require(process.env.PW || 'playwright');

const here = __dirname;
const docs = [
  { src: 'deck.html', pdf: 'Uplink-Pitch-Deck.pdf' },
  { src: 'one-pager.html', pdf: 'Uplink-One-Pager.pdf' },
  { src: 'product-security.html', pdf: 'Uplink-Product-and-Security.pdf' },
];

(async () => {
  const png = process.argv.includes('--png');
  fs.mkdirSync(path.join(here, 'pdf'), { recursive: true });
  if (png) fs.mkdirSync(path.join(here, 'png'), { recursive: true });
  const browser = await chromium.launch();
  for (const d of docs) {
    const file = path.join(here, d.src);
    if (!fs.existsSync(file)) continue;
    const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
    await page.goto('file://' + file, { waitUntil: 'networkidle' });
    await page.evaluate(() => document.fonts.ready);
    await page.pdf({ path: path.join(here, 'pdf', d.pdf), preferCSSPageSize: true, printBackground: true });
    if (png) {
      // Each page as it prints: the elements the document marks as pages (.slide or .page).
      const pages = await page.$$('.slide, .page');
      let i = 1;
      for (const el of pages) await el.screenshot({ path: path.join(here, 'png', `${d.src.replace('.html', '')}-${String(i++).padStart(2, '0')}.png`) });
    }
    console.log('printed', d.pdf);
    await page.close();
  }
  await browser.close();
})();
