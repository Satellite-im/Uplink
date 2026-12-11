#!/usr/bin/env node
// Builds "Uplink: The Complete Guide" from chapters/*.md, in two forms:
//   index.html   one self-contained page in the docs' look, for a phone or any small screen: a chapter at a time, light
//                and dark, text size, contents with what you've read, and your place kept in the browser
//   Uplink-The-Complete-Guide.epub  for a Kindle (Send to Kindle takes EPUB), each figure drawn as a colour picture
//   uplink-the-complete-guide.md    the words alone, for AI agents and other readers that don't browse (Matt,
//                                   2026-12-10: "do the other 9 items"), each figure as its caption; /llms.txt names it
//
//   node tool/build-book.mjs            both, into site/docs/the_book/ (index.html and the .epub)
//   node tool/build-book.mjs --no-epub  the reader alone (no pictures to draw; the .epub there is kept)
//   node tool/build-book.mjs --book tech  the technical book, "Uplink: Under the Hood" (Matt, 2026-12-10: "Make a
//                                        version of the book focused on the technical side of things ... shorter ...
//                                        heavier on the tech"): docs-src/book-tech/chapters into
//                                        site/docs/under_the_hood/, in the same reader, its own progress kept apart
// Source: docs-src/book/ (and docs-src/book-tech/). Then deploy the site as usual (tool/deploy-site.mjs).
//
// Markdown read: '# ' title (one per file), '## ', '### ', paragraphs, '- ' and '1. ' lists, '> ' asides ('> **Tip.** …'),
// '| tables |', **bold**, *italic*, `code`, '---'. A figure is raw HTML from a line '<figure>' to a line '</figure>',
// holding the docs' mock tags (tool/build-docs.mjs) and a <figcaption>. A file named like '07-part.md' is a part's page.
// A fenced block, from a line '```' to the next, is code, kept as written (the technical book's excerpts and diagrams).
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { deflateRawSync } from 'node:zlib';
import { decode } from './lib/html_md.mjs';
import { ORIGIN } from './lib/site_facts.mjs';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const HERE = join(ROOT, 'docs-src/book'); // the reader's CSS and script, the EPUB's CSS (and the guide's chapters)
const AUTHOR = 'Matt Wisniewski';
// The books: each its chapters, its cover (1264x1680, a Kindle Colorsoft's screen, 3:4), where it is served and what
// it is called. Both are read in the same reader; each keeps your place under its own name.
const BOOKS = {
  guide: {
    chapters: join(HERE, 'chapters'),
    cover: join(HERE, 'cover.jpg'), // Matt's picture, 2026-12-08
    dir: 'the_book', // served at /docs/the_book/ (tool/build-docs.mjs leaves it be)
    epub: 'Uplink-The-Complete-Guide.epub',
    md: 'uplink-the-complete-guide.md',
    title: 'Uplink: The Complete Guide',
    sub: 'Every part of the app, from your first message to the relays that carry it',
    description: `A book-length guide to the Uplink messaging app, by ${AUTHOR}: every part of the app, from your first message to the relays that carry it. Read it here a chapter at a time, or download it for a Kindle.`,
    version: 'Uplink 0.13.43',
    progress: 'uplink-book-progress',
    source: 'https://github.com/UplinkMessenger/uplink-docs/tree/main/book',
    bookId: 'urn:uuid:6b1f6b8e-5d0b-4c55-9a43-1e2f0c0d1343',
  },
  tech: {
    chapters: join(ROOT, 'docs-src/book-tech/chapters'),
    cover: join(ROOT, 'docs-src/book-tech/cover.jpg'), // drawn by docs-src/book-tech/cover.cjs from the site's look
    dir: 'under_the_hood',
    epub: 'Uplink-Under-the-Hood.epub',
    md: 'uplink-under-the-hood.md',
    title: 'Uplink: Under the Hood',
    sub: 'How Uplink is built: its security, how data travels, the relays, the SDK and the chain',
    description: `The technical book of the Uplink messaging app, by ${AUTHOR}: how it is built, how its security works, how data travels, the relays, the SDK and Monad. Six parts of half an hour to an hour each; read it here a chapter at a time, or download it for a Kindle.`,
    version: 'Uplink 0.13.59',
    progress: 'uplink-tech-book-progress',
    source: 'https://github.com/UplinkMessenger/uplink-docs/tree/main/book-tech',
    bookId: 'urn:uuid:3c0d7f52-8a1e-4b6f-9d2a-5e7c1b4a9f60',
  },
};
const bookArg = process.argv.indexOf('--book');
const BOOK = BOOKS[bookArg > 0 ? process.argv[bookArg + 1] : 'guide'];
if (!BOOK) throw new Error(`--book is one of: ${Object.keys(BOOKS).join(', ')}`);
const OUT = join(ROOT, 'site/docs', BOOK.dir);
const EPUB_NAME = BOOK.epub;
const MD_NAME = BOOK.md;
const URL = `${ORIGIN}/docs/${BOOK.dir}/`; // the reader's own address, for search and AI agents
const COVER = BOOK.cover;
mkdirSync(OUT, { recursive: true });
const TITLE = BOOK.title;
const SUB = BOOK.sub;
const DESCRIPTION = BOOK.description;
const VERSION = BOOK.version;
const today = new Date().toLocaleDateString('en-CA'); // the local date, YYYY-MM-DD

// --- Markdown --------------------------------------------------------------------------------------------------------

const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const inline = (s) => esc(s)
  .replace(/`([^`]+)`/g, '<code>$1</code>')
  .replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>')
  .replace(/(^|[^\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])/g, '$1<em>$2</em>')
  .replace(/ › /g, '&#8239;›&#8239;');
const slug = (s) => s.toLowerCase().replace(/<[^>]+>/g, '').replace(/&[a-z#0-9]+;/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

function convert(md, figures) {
  const out = []; const heads = [];
  let para = [], list = null, quote = [], table = [], fig = null, code = null;
  const flushPara = () => { if (para.length) { out.push(`<p>${inline(para.join(' '))}</p>`); para = []; } };
  const flushList = () => { if (list) { out.push(`<${list.tag}>${list.items.map((i) => `<li>${inline(i)}</li>`).join('')}</${list.tag}>`); list = null; } };
  const flushQuote = () => {
    if (!quote.length) return;
    const first = quote.join(' ').match(/^\*\*([^*]+?)\.?\*\*\s*/);
    const kind = first ? first[1].toLowerCase() : '';
    // A card's kind is its first bold words: the technical book's tips, key ideas, architecture and reasons each have
    // a colour of their own (Matt, 2026-12-10: "cards with helpful tips and info").
    const cls = /warn|careful|caution|watch/.test(kind) ? 'warn' : /soon|coming|not yet|testnet/.test(kind) ? 'soon'
      : /^tip/.test(kind) ? 'tip' : /key idea|in short|remember/.test(kind) ? 'key' : /architecture/.test(kind) ? 'arch' : /^why/.test(kind) ? 'why' : '';
    const body = convert(quote.join('\n'), figures).html;
    out.push(`<aside class="note${cls ? ` ${cls}` : ''}"><div>${body}</div></aside>`);
    quote = [];
  };
  const flushTable = () => {
    if (!table.length) return;
    const rows = table.filter((r) => !/^\|?\s*:?-{2,}/.test(r)).map((r) => r.trim().replace(/^\||\|$/g, '').split('|').map((c) => c.trim()));
    out.push(`<div class="table"><table><thead><tr>${rows[0].map((c) => `<th>${inline(c)}</th>`).join('')}</tr></thead><tbody>${rows.slice(1).map((r) => `<tr>${r.map((c) => `<td>${inline(c)}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`);
    table = [];
  };
  const flushAll = () => { flushPara(); flushList(); flushQuote(); flushTable(); };
  for (const raw of md.split('\n')) {
    const line = raw.replace(/\s+$/, '');
    if (code !== null) {
      if (line.trim().startsWith('```')) { out.push(`<pre class="code"><code>${esc(code.join('\n'))}</code></pre>`); code = null; }
      else code.push(raw.replace(/\s+$/, ''));
      continue;
    }
    if (line.trim().startsWith('```')) { flushAll(); code = []; continue; }
    if (fig !== null) {
      fig.push(line);
      if (line.trim() === '</figure>') { figures.push(fig.join('\n')); out.push(`@@FIG${figures.length - 1}@@`); fig = null; }
      continue;
    }
    if (line.trim().startsWith('<figure')) { flushAll(); fig = [line]; if (line.includes('</figure>')) { figures.push(line); out.push(`@@FIG${figures.length - 1}@@`); fig = null; } continue; }
    if (line.startsWith('>')) { flushPara(); flushList(); flushTable(); quote.push(line.replace(/^>\s?/, '')); continue; }
    flushQuote();
    if (line.startsWith('|')) { flushPara(); flushList(); table.push(line); continue; }
    flushTable();
    if (!line.trim()) { flushPara(); flushList(); continue; }
    let m = line.match(/^(#{1,3}) (.*)/);
    if (m) {
      flushAll();
      const n = m[1].length; const id = `${slug(m[2])}-${heads.length}`;
      heads.push({ n, text: m[2], id });
      if (n > 1) out.push(`<h${n} id="${id}">${inline(m[2])}</h${n}>`);
      continue;
    }
    if (line.trim() === '---') { flushAll(); out.push('<hr>'); continue; }
    m = line.match(/^\s*[-*] (.*)/);
    if (m) { flushPara(); if (!list || list.tag !== 'ul') { flushList(); list = { tag: 'ul', items: [] }; } list.items.push(m[1]); continue; }
    m = line.match(/^\s*\d+[.)] (.*)/);
    if (m) { flushPara(); if (!list || list.tag !== 'ol') { flushList(); list = { tag: 'ol', items: [] }; } list.items.push(m[1]); continue; }
    if (list && /^\s{2,}/.test(raw)) { list.items[list.items.length - 1] += ` ${line.trim()}`; continue; }
    flushList();
    para.push(line.trim());
  }
  if (fig) throw new Error(`A figure is not closed: ${fig.slice(0, 3).join(' ')}`);
  if (code) throw new Error(`A code block is not closed: ${code.slice(0, 3).join(' ')}`);
  flushAll();
  return { html: out.join('\n'), heads };
}

// --- Chapters --------------------------------------------------------------------------------------------------------

const chapDir = BOOK.chapters;
const files = readdirSync(chapDir).filter((f) => f.endsWith('.md')).sort();
const figures = [];
let part = null;
const chapters = files.map((f) => {
  const md = readFileSync(join(chapDir, f), 'utf8');
  // Footnotes (the technical book's): '[^n]' in the text, and a line '[^n]: …' for each, gathered at the chapter's end.
  const notes = [];
  const body = md.replace(/^\[\^([\w-]+)\]:[ \t]*(.*)$/gm, (_, n, t) => { notes.push({ n, t }); return ''; });
  const conv = convert(body, figures);
  const heads = conv.heads;
  const chap = f.replace(/\.md$/, '').replace(/[^a-z0-9-]/gi, '');
  const known = new Set(notes.map((x) => x.n));
  let html = conv.html.replace(/\[\^([\w-]+)\]/g, (m, n) => (known.has(n) ? `<sup class="fn"><a href="#fn-${chap}-${n}" id="fnref-${chap}-${n}">${esc(n)}</a></sup>` : m));
  if (notes.length) html += `\n<section class="footnotes"><h2 id="notes-${chap}">Notes</h2><ol>${notes.map((x) => `<li id="fn-${chap}-${x.n}">${inline(x.t)} <a class="fn-back" href="#fnref-${chap}-${x.n}" aria-label="Back to the text">↩</a></li>`).join('')}</ol></section>`;
  const isPart = /^\d+-part/.test(f);
  const title = heads[0]?.text ?? f;
  if (isPart) part = title.replace(/^Part [A-Za-z]+:\s*/, '');
  const words = (md.replace(/<figure[\s\S]*?<\/figure>/g, '').replace(/```[\s\S]*?```/g, '').match(/[A-Za-z0-9']+/g) ?? []).length;
  return { md, file: f, id: f.replace(/\.md$/, '').replace(/^\d+-/, '').replace(/[^a-z0-9-]/g, '') + '-' + f.slice(0, 2), title, heads, html, isPart, part: isPart ? null : part, words, partTitle: isPart ? title : null };
});
const totalWords = chapters.reduce((n, c) => n + c.words, 0);

// The figures, drawn by the docs' own tags.
const tmp = join(ROOT, 'build/book-tmp'); mkdirSync(tmp, { recursive: true });
const pieces = figures.map((f) => f.replace(/^\s*<figure[^>]*>/, '').replace(/<\/figure>\s*$/, ''));
// The bar's own icons ride along with the last piece, so they are in the sprite too.
writeFileSync(join(tmp, 'figs-in.json'), JSON.stringify([...pieces, '<m-btn icon="list"/><m-btn icon="type"/><m-btn icon="sun-moon"/><m-btn icon="x"/>']));
execFileSync('node', [join(ROOT, 'tool/build-docs.mjs'), '--expand', join(tmp, 'figs-in.json'), join(tmp, 'figs-out.json')], { cwd: ROOT, stdio: 'inherit' });
const drawn = JSON.parse(readFileSync(join(tmp, 'figs-out.json'), 'utf8'));
const figHtml = drawn.pieces.slice(0, figures.length).map((h) => h.replace(/\/docs\/icons\.svg#/g, '#'));
const sprite = drawn.sprite.replace('<svg ', '<svg style="display:none" ');
// A figure's own caption is its last <figcaption> (a mock's `caption` may draw one of its own inside it).
const splitCap = (h) => {
  const at = h.lastIndexOf('<figcaption>');
  const m = at >= 0 ? h.slice(at).match(/^<figcaption>([\s\S]*?)<\/figcaption>\s*$/) : null;
  return m ? { inner: h.slice(0, at), cap: m[1] } : { inner: h, cap: '' };
};
const figureBlock = (i) => {
  const { inner, cap } = splitCap(figHtml[i]);
  return `<figure class="fig" id="fig-${i}"><div class="fig-art">${inner}</div>${cap ? `<figcaption>${cap}</figcaption>` : ''}</figure>`;
};

// --- The reader --------------------------------------------------------------------------------------------------------

const css = (p) => readFileSync(join(ROOT, p), 'utf8');
const readerCss = readFileSync(join(HERE, 'reader.css'), 'utf8');
const readerJs = readFileSync(join(HERE, 'reader.js'), 'utf8').replace("'uplink-book-progress'", JSON.stringify(BOOK.progress));
const logo = `data:image/webp;base64,${readFileSync(join(ROOT, 'site/art/uplink-logo.webp')).toString('base64')}`;
const minutes = (w) => Math.max(1, Math.round(w / 230));

const toc = [];
for (const c of chapters) {
  if (c.isPart) toc.push(`<li class="toc-part"><a href="#${c.id}" data-ch="${c.id}">${esc(c.title)}</a></li>`);
  else toc.push(`<li><a href="#${c.id}" data-ch="${c.id}"><span class="toc-t">${esc(c.title)}</span><span class="toc-m"><span class="toc-bar"><i></i></span><small>${minutes(c.words)} min</small></span></a></li>`);
}
const sections = chapters.map((c) => {
  const body = c.html.replace(/@@FIG(\d+)@@/g, (_, i) => figureBlock(+i));
  if (c.isPart) {
    return `<section class="chapter part" id="${c.id}" data-title="${esc(c.title)}" hidden><div class="part-inner"><div class="crumb"><span class="needle" aria-hidden="true"></span>${esc(c.title.split(':')[0])}</div><h1>${esc(c.title.replace(/^Part [A-Za-z]+:\s*/, ''))}</h1>${body}</div></section>`;
  }
  const outline = c.heads.filter((h) => h.n === 2);
  return `<section class="chapter" id="${c.id}" data-title="${esc(c.title)}" data-words="${c.words}" hidden>
<div class="crumb"><span class="needle" aria-hidden="true"></span>${esc(c.part ?? 'Uplink')}</div>
<h1>${esc(c.title)}</h1>
<p class="meta">${minutes(c.words)} minute read${outline.length > 1 ? ` · ${outline.length} sections` : ''}</p>
${outline.length > 2 ? `<details class="outline"><summary>In this chapter</summary><ol>${outline.map((h) => `<li><a href="#${h.id}">${inline(h.text)}</a></li>`).join('')}</ol></details>` : ''}
${body}
</section>`;
}).join('\n');

const reader = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>${esc(TITLE)}</title>
<meta name="description" content="${esc(DESCRIPTION)}">
<link rel="canonical" href="${URL}">
<link rel="alternate" type="text/markdown" href="${MD_NAME}" title="The book as Markdown">
<meta property="og:type" content="book">
<meta property="og:site_name" content="Uplink">
<meta property="og:title" content="${esc(TITLE)}">
<meta property="og:description" content="${esc(DESCRIPTION)}">
<meta property="og:url" content="${URL}">
<meta property="og:image" content="${URL}cover.jpg">
<meta property="og:image:width" content="1264">
<meta property="og:image:height" content="1680">
<meta name="twitter:card" content="summary">
<script type="application/ld+json">${JSON.stringify({
  '@context': 'https://schema.org',
  '@type': 'Book',
  '@id': `${URL}#book`,
  name: TITLE,
  alternativeHeadline: SUB,
  description: DESCRIPTION,
  url: URL,
  image: `${URL}cover.jpg`,
  author: { '@type': 'Person', name: AUTHOR },
  publisher: { '@type': 'Organization', '@id': `${ORIGIN}/#org`, name: 'Satellite.im', url: `${ORIGIN}/` },
  inLanguage: 'en',
  bookFormat: 'https://schema.org/EBook',
  workExample: { '@type': 'Book', bookFormat: 'https://schema.org/EBook', encodingFormat: 'application/epub+zip', url: `${URL}${EPUB_NAME}` },
}).replace(/</g, '\\u003c')}</script>
<meta name="claude:search" content="A book-length guide to the Uplink messaging app, read one chapter at a time in the look of its documentation, with drawings of the app's screens. A contents drawer shows how far you are through each chapter, the page remembers where you stopped, and it has light and dark and a text size control. An e-reader, manual or handbook.">
<meta name="theme-color" content="#040406">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Saira:ital,wght@0,500;0,600;0,700;1,700;1,800;1,900&amp;display=swap">
<script src="/stats.js" defer></script>
<script>try{var t=localStorage.getItem('uplink-book-theme');if(t)document.documentElement.dataset.theme=t;var z=localStorage.getItem('uplink-book-size');if(z)document.documentElement.style.setProperty('--read-size',z+'px')}catch(e){}</script>
<style>${css('packages/glacier/assets/css/tokens.css')}</style>
<style>${css('docs-src/docs.css')}</style>
<style>${readerCss}</style>
</head>
<body>
${sprite}
<header class="bar">
  <button class="bar-btn" id="open-toc" type="button" aria-label="Contents" aria-controls="toc" aria-expanded="false"><svg class="i"><use href="#list"/></svg></button>
  <div class="bar-title"><img src="${logo}" alt="" width="40" height="31"><span id="bar-title">${esc(TITLE)}</span></div>
  <button class="bar-btn" id="size" type="button" aria-label="Text size"><svg class="i"><use href="#type"/></svg></button>
  <button class="bar-btn" id="theme" type="button" aria-label="Light or dark"><svg class="i"><use href="#sun-moon"/></svg></button>
  <div class="progress" aria-hidden="true"><i id="progress"></i></div>
</header>
<div class="sizes" id="sizes" hidden><button type="button" data-step="-1" aria-label="Smaller text">A−</button><span id="size-now">17</span><button type="button" data-step="1" aria-label="Larger text">A+</button></div>
<nav class="contents" id="toc" aria-label="Contents" hidden>
  <div class="toc-head"><b>Contents</b><span id="book-read">0% read</span><button class="bar-btn" id="close-toc" type="button" aria-label="Close"><svg class="i"><use href="#x"/></svg></button></div>
  <ol>
  <li class="toc-cover"><a href="#cover" data-ch="cover">Cover</a></li>
  ${toc.join('\n  ')}
  </ol>
</nav>
<div class="scrim" id="scrim" hidden></div>
<main id="book" class="page">
<section class="chapter cover" id="cover" data-title="${esc(TITLE)}">
  <img class="cover-art" src="cover.jpg" alt="${esc(TITLE)}, by ${esc(AUTHOR)}" width="1264" height="1680">
  <h1 class="sr">${esc(TITLE)}</h1>
  <p class="byline">By ${esc(AUTHOR)}</p>
  <p class="lede">${esc(SUB)}.</p>
  <p class="meta">Written for ${VERSION} · ${today} · ${chapters.filter((c) => !c.isPart).length} chapters · about ${Math.round(totalWords / 230 / 60 * 10) / 10} hours</p>
  <div class="resume" id="resume" hidden><p>You were reading <b id="resume-title"></b>.</p><button type="button" class="go" id="resume-go">Pick up where you left off</button></div>
  <button type="button" class="go ghost" id="start">Start from the beginning</button>
  <p class="cover-links"><a href="${EPUB_NAME}" download>Download for Kindle (EPUB)</a> · <a href="/docs/">Back to the docs</a> · <a href="${BOOK.source}">Source on GitHub</a></p>
</section>
${sections}
<nav class="prevnext" id="prevnext"><a class="prev" id="prev" href="#"><small>Previous</small><span></span></a><a class="next" id="next" href="#"><small>Next</small><span></span></a></nav>
</main>
<div class="toast" id="toast" hidden></div>
<script>${readerJs}</script>
</body>
</html>
`;
writeFileSync(join(OUT, 'index.html'), reader);
writeFileSync(join(OUT, 'cover.jpg'), readFileSync(COVER));

// --- The Markdown --------------------------------------------------------------------------------------------------------
// The chapters as written, one file: the book's title its only '# ', a part's '## ', a chapter's '### ' (the foreword's,
// before any part, '## '), and each figure its caption, as the docs' Markdown draws one (tool/lib/html_md.mjs).
const captionOf = (f) => {
  const m = [...f.matchAll(/<figcaption>([\s\S]*?)<\/figcaption>/g)].at(-1);
  return m ? decode(m[1].replace(/<[^>]+>/g, '')).replace(/\s+/g, ' ').trim() : '';
};
const mdChapter = (c) => c.md
  .replace(/^[ \t]*<figure[\s\S]*?<\/figure>[ \t]*$/gm, (f) => { const cap = captionOf(f); return cap ? `*Picture of the app: ${cap}*` : ''; })
  .split(/(^```[^\n]*\n[\s\S]*?^```[ \t]*$)/m)
  .map((piece, i) => (i % 2 ? piece : piece.replace(/^(#{1,4}) /gm, (_, h) => `${'#'.repeat(h.length + (c.isPart || !c.part ? 1 : 2))} `)))
  .join('')
  .replace(/\n{3,}/g, '\n\n')
  .trim();
writeFileSync(join(OUT, MD_NAME), `# ${TITLE}

*${SUB}.*

By ${AUTHOR}. Written for ${VERSION}. To read on the web: ${URL} · For a Kindle (EPUB): ${URL}${EPUB_NAME}

${chapters.map(mdChapter).join('\n\n')}

---

This book on the web: ${URL}
`);
console.log(`reader.html: ${chapters.length} files, ${figures.length} figures, ${totalWords.toLocaleString()} words, about ${(totalWords / 230 / 60).toFixed(1)} hours`);

if (process.argv.includes('--no-epub')) process.exit(0);

// --- The pictures, for the EPUB ----------------------------------------------------------------------------------------

const PW = process.env.PLAYWRIGHT ?? `${process.env.HOME}/.npm/_npx/e41f203b7505f1fb/node_modules`;
const { chromium } = createRequire(join(PW, 'x.js'))('playwright');
const browser = await chromium.launch();
const pageP = await browser.newPage({ viewport: { width: 460, height: 900 }, deviceScaleFactor: 2 });
const figPage = `<!doctype html><html data-theme="dark"><head><meta charset="utf-8"><style>${css('packages/glacier/assets/css/tokens.css')}</style><style>${css('docs-src/docs.css')}</style><style>${readerCss}</style>
<style>html,body{background:transparent!important}body{margin:0;padding:12px}body::before{display:none!important}.fig{margin:0!important;width:max-content;max-width:436px}.fig figcaption{display:none}#wrap{display:inline-block}</style></head><body>${sprite}<div id="wrap"></div></body></html>`;
await pageP.setContent(figPage, { waitUntil: 'load' });
const imgDir = join(tmp, 'img'); rmSync(imgDir, { recursive: true, force: true }); mkdirSync(imgDir, { recursive: true });
const images = [];
for (let i = 0; i < figHtml.length; i++) {
  await pageP.evaluate((h) => { document.getElementById('wrap').innerHTML = h; }, figureBlock(i));
  const el = await pageP.$('#wrap .fig');
  const png = await el.screenshot({ omitBackground: true, type: 'png' });
  images.push(png);
}
// The drawn diagrams (```) as pictures too: a Kindle's page holds about 40 characters of a fixed-width face and the
// diagrams run to 60-100, so as text their lines wrap and the boxes fall apart; drawn sharp, the page scales them to
// its width and a tap zooms in. Black on white, so a reader's dark mode doesn't lose them.
const codeAt = new Map();
const codePage = await browser.newPage({ viewport: { width: 1400, height: 900 }, deviceScaleFactor: 3 });
await codePage.setContent('<!doctype html><html><head><meta charset="utf-8"><style>html,body{margin:0;background:#fff}pre{display:inline-block;margin:0;padding:12px 14px;font:13px/1.45 Menlo,"DejaVu Sans Mono",monospace;color:#111;background:#fff;white-space:pre}</style></head><body><pre id="d"></pre></body></html>');
for (const c of chapters) {
  for (const m of c.html.matchAll(/<pre class="code"><code>([\s\S]*?)<\/code><\/pre>/g)) {
    if (codeAt.has(m[0])) continue;
    await codePage.evaluate((h) => { document.getElementById('d').innerHTML = h; }, m[1]);
    codeAt.set(m[0], images.length);
    images.push(await (await codePage.$('#d')).screenshot({ type: 'png' }));
  }
}
await browser.close();
// Squeezed to a palette where pngquant is installed (the site serves the .epub from git): about a third the size.
try {
  execFileSync('pngquant', ['--version'], { stdio: 'ignore' });
  for (let i = 0; i < images.length; i++) {
    const at = join(imgDir, `f${i}.png`);
    writeFileSync(at, images[i]);
    execFileSync('pngquant', ['--quality=70-95', '--speed=1', '--force', '--ext', '.png', at]);
    images[i] = readFileSync(at);
  }
} catch { /* no pngquant: the full pictures */ }
console.log(`${images.length} pictures drawn`);

// --- The EPUB ----------------------------------------------------------------------------------------------------------

const xesc = (s) => esc(s).replace(/"/g, '&quot;');
const epubCss = readFileSync(join(HERE, 'epub.css'), 'utf8');
const capOf = (i) => splitCap(figHtml[i]).cap;
const xhtml = (title, body, cls = '') => `<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" lang="en" xml:lang="en">
<head><meta charset="utf-8"/><title>${xesc(title)}</title><link rel="stylesheet" type="text/css" href="style.css"/></head>
<body${cls ? ` class="${cls}"` : ''}>${body}</body></html>`;
// XHTML wants closed tags and no bare entities HTML allows.
const toX = (h) => h.replace(/<hr>/g, '<hr/>').replace(/<br>/g, '<br/>').replace(/&#8239;/g, '&#x202F;');
const docs = [];
docs.push({ id: 'cover', href: 'cover.xhtml', title: 'Cover', html: xhtml(TITLE, `<div class="coverart"><img src="img/cover.jpg" alt="${xesc(TITLE)}, by ${xesc(AUTHOR)}"/></div>`, 'coverpage') });
const contents = [];
chapters.forEach((c, n) => {
  const href = `c${String(n).padStart(2, '0')}.xhtml`;
  let body = c.html.replace(/<pre class="code"><code>[\s\S]*?<\/code><\/pre>/g, (b) => `<div class="figure diagram"><img src="img/fig-${codeAt.get(b)}.png" alt="A diagram"/></div>`)
    .replace(/@@FIG(\d+)@@/g, (_, i) => `<div class="figure"><img src="img/fig-${i}.png" alt="${xesc(capOf(+i).replace(/<[^>]+>/g, ''))}"/>${capOf(+i) ? `<p class="caption">${capOf(+i)}</p>` : ''}</div>`);
  body = c.isPart
    ? `<div class="part"><p class="kicker">${esc(c.title.split(':')[0])}</p><h1>${esc(c.title.replace(/^Part [A-Za-z]+:\s*/, ''))}</h1>${body}</div>`
    : `<p class="kicker">${esc(c.part ?? 'Uplink')}</p><h1>${esc(c.title)}</h1>${body}`;
  docs.push({ id: `c${n}`, href, title: c.title, html: xhtml(c.title, toX(body)), chapter: c });
  contents.push(c.isPart ? `<p class="toc-part"><a href="${href}">${esc(c.title)}</a></p>` : `<p class="toc-ch"><a href="${href}">${esc(c.title)}</a></p>`);
});
docs.splice(1, 0, { id: 'toc', href: 'toc.xhtml', title: 'Contents', html: xhtml('Contents', `<h1>Contents</h1>${contents.join('')}`) });

let navOl = ''; let open = false;
for (const d of docs.slice(2)) {
  const c = d.chapter;
  if (c.isPart) { if (open) navOl += '</ol></li>'; navOl += `<li><a href="${d.href}">${esc(c.title)}</a><ol>`; open = true; continue; }
  const subs = c.heads.filter((h) => h.n === 2).map((h) => `<li><a href="${d.href}#${h.id}">${inline(h.text)}</a></li>`).join('');
  navOl += `<li><a href="${d.href}">${esc(c.title)}</a>${subs ? `<ol>${subs}</ol>` : ''}</li>`;
}
if (open) navOl += '</ol></li>';
const nav = xhtml('Contents', toX(`<nav epub:type="toc" id="toc"><h1>Contents</h1><ol>${navOl}</ol></nav><nav epub:type="landmarks" hidden="hidden"><ol><li><a epub:type="toc" href="toc.xhtml">Contents</a></li><li><a epub:type="bodymatter" href="${docs[2].href}">Start</a></li></ol></nav>`));
const bookId = BOOK.bookId;
const ncx = `<?xml version="1.0" encoding="utf-8"?><ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head><meta name="dtb:uid" content="${bookId}"/></head><docTitle><text>${xesc(TITLE)}</text></docTitle><navMap>${docs.slice(1).map((d, i) => `<navPoint id="n${i}" playOrder="${i + 1}"><navLabel><text>${xesc(d.title)}</text></navLabel><content src="${d.href}"/></navPoint>`).join('')}</navMap></ncx>`;
const coverJpg = readFileSync(COVER);
const fontPath = join(ROOT, 'site/fonts/InterVariable-latin.ttf');
const manifest = [
  '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>',
  '<item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>',
  '<item id="css" href="style.css" media-type="text/css"/>',
  '<item id="cover-image" href="img/cover.jpg" media-type="image/jpeg" properties="cover-image"/>',
  '<item id="font" href="fonts/Inter.ttf" media-type="font/ttf"/>',
  ...images.map((_, i) => `<item id="fig${i}" href="img/fig-${i}.png" media-type="image/png"/>`),
  ...docs.map((d) => `<item id="${d.id}" href="${d.href}" media-type="application/xhtml+xml"/>`),
].join('');
const opf = `<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid" xml:lang="en">
<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="bookid">${bookId}</dc:identifier><dc:title>${xesc(TITLE)}</dc:title><dc:creator>${xesc(AUTHOR)}</dc:creator><dc:language>en</dc:language><dc:date>${today}</dc:date><meta property="dcterms:modified">${new Date().toISOString().replace(/\.\d+Z$/, 'Z')}</meta><meta name="cover" content="cover-image"/></metadata>
<manifest>${manifest}</manifest>
<spine toc="ncx">${docs.map((d) => `<itemref idref="${d.id}"/>`).join('')}</spine>
<guide><reference type="cover" title="Cover" href="cover.xhtml"/><reference type="toc" title="Contents" href="toc.xhtml"/><reference type="text" title="Start" href="${docs[2].href}"/></guide>
</package>`;
const container = '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>';

// A small zip writer: mimetype first and stored, the rest deflated.
function crc32(buf) { let c, crc = 0xffffffff; for (let n = 0; n < buf.length; n++) { c = (crc ^ buf[n]) & 0xff; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crc = (crc >>> 8) ^ c; } return (crc ^ 0xffffffff) >>> 0; }
function zip(entries) {
  const locals = []; const centrals = []; let offset = 0;
  for (const [name, data0, store] of entries) {
    const data = Buffer.isBuffer(data0) ? data0 : Buffer.from(data0, 'utf8');
    const body = store ? data : deflateRawSync(data, { level: 9 });
    const nameB = Buffer.from(name); const crc = crc32(data);
    const lh = Buffer.alloc(30); lh.writeUInt32LE(0x04034b50, 0); lh.writeUInt16LE(20, 4); lh.writeUInt16LE(0, 6); lh.writeUInt16LE(store ? 0 : 8, 8);
    lh.writeUInt32LE(0, 10); lh.writeUInt32LE(crc, 14); lh.writeUInt32LE(body.length, 18); lh.writeUInt32LE(data.length, 22); lh.writeUInt16LE(nameB.length, 26); lh.writeUInt16LE(0, 28);
    const ch = Buffer.alloc(46); ch.writeUInt32LE(0x02014b50, 0); ch.writeUInt16LE(20, 4); ch.writeUInt16LE(20, 6); ch.writeUInt16LE(0, 8); ch.writeUInt16LE(store ? 0 : 8, 10);
    ch.writeUInt32LE(0, 12); ch.writeUInt32LE(crc, 16); ch.writeUInt32LE(body.length, 20); ch.writeUInt32LE(data.length, 24); ch.writeUInt16LE(nameB.length, 28); ch.writeUInt32LE(offset, 42);
    locals.push(lh, nameB, body); centrals.push(ch, nameB); offset += 30 + nameB.length + body.length;
  }
  const cd = Buffer.concat(centrals); const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0); end.writeUInt16LE(entries.length, 8); end.writeUInt16LE(entries.length, 10); end.writeUInt32LE(cd.length, 12); end.writeUInt32LE(offset, 16);
  return Buffer.concat([...locals, cd, end]);
}
const entries = [
  ['mimetype', 'application/epub+zip', true],
  ['META-INF/container.xml', container],
  ['OEBPS/content.opf', opf],
  ['OEBPS/nav.xhtml', nav],
  ['OEBPS/toc.ncx', ncx],
  ['OEBPS/style.css', epubCss],
  ['OEBPS/img/cover.jpg', coverJpg],
  ['OEBPS/fonts/Inter.ttf', readFileSync(fontPath)],
  ...images.map((b, i) => [`OEBPS/img/fig-${i}.png`, b, true]),
  ...docs.map((d) => [`OEBPS/${d.href}`, d.html]),
];
const epubPath = join(OUT, EPUB_NAME);
writeFileSync(epubPath, zip(entries));
console.log(`${epubPath} (${(readFileSync(epubPath).length / 1e6).toFixed(1)} MB)`);
