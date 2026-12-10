/**
 * A docs page's HTML as Markdown, for the copies AI agents and other readers without a browser fetch (/docs/<slug>.md,
 * /llms-full.txt; Matt, 2026-12-10, of "what improvements can we do to the website to support indexing by AI agents":
 * "do the other 9 items"). tool/build-docs.mjs gives it a page's body with the mock tags already expanded.
 *
 * What it keeps: headings, paragraphs, lists (numbered steps too), tables, code (with its language), links (made whole
 * with the site's address), notes as quotes, and a drawing of the app as its caption alone ("Picture of the app: …"),
 * since a drawing's labels read as nonsense out of it. What it drops: icons, buttons, scripts and the language switch.
 * Small and with no packages, as the rest of tool/ is: the docs' HTML is our own and well formed.
 */

const VOID = new Set(['area', 'base', 'br', 'col', 'embed', 'hr', 'img', 'input', 'link', 'meta', 'source', 'track', 'wbr']);
const DROP = new Set(['svg', 'button', 'script', 'style', 'template', 'input', 'select', 'textarea', 'canvas', 'video', 'audio', 'iframe', 'noscript']);
const BLOCK = new Set(['p', 'div', 'section', 'article', 'aside', 'main', 'header', 'footer', 'nav', 'ul', 'ol', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'pre', 'table', 'thead', 'tbody', 'tr', 'figure', 'figcaption', 'blockquote', 'details', 'summary', 'dl', 'dt', 'dd', 'hr', 'form', 'fieldset']);
const NAMED = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ', rsaquo: '›', lsaquo: '‹', hellip: '…', mdash: '—', ndash: '–', times: '×', rarr: '→', larr: '←', middot: '·', bull: '•', copy: '©', lsquo: '‘', rsquo: '’', ldquo: '“', rdquo: '”', minus: '−', thinsp: ' ', ensp: ' ', emsp: ' ' };

export const decode = (s) => s.replace(/&(#x[0-9a-f]+|#[0-9]+|[a-z]+);/gi, (all, e) => {
  if (e[0] === '#') return String.fromCodePoint(e[1] === 'x' || e[1] === 'X' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10));
  return NAMED[e.toLowerCase()] ?? all;
});

function attrsOf(text) {
  const a = {};
  for (const m of text.matchAll(/([a-zA-Z_:][a-zA-Z0-9_:.-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/g)) a[m[1].toLowerCase()] = decode(m[2] ?? m[3] ?? m[4] ?? '');
  return a;
}

/** The HTML as a tree of { tag, attrs, kids } and { text }. */
export function parse(html) {
  const clean = html.replace(/<(script|style)\b[\s\S]*?<\/\1>/gi, '').replace(/<!--[\s\S]*?-->/g, '');
  const root = { tag: '#root', attrs: {}, kids: [] };
  const stack = [root];
  const re = /<(\/?)([a-zA-Z][a-zA-Z0-9-]*)((?:[^>"']|"[^"]*"|'[^']*')*?)(\/?)>|([^<]+|<)/g;
  for (const m of clean.matchAll(re)) {
    const top = stack[stack.length - 1];
    if (m[5] !== undefined) { top.kids.push({ text: decode(m[5]) }); continue; }
    const tag = m[2].toLowerCase();
    if (m[1]) {
      for (let i = stack.length - 1; i > 0; i--) if (stack[i].tag === tag) { stack.length = i; break; }
      continue;
    }
    const node = { tag, attrs: attrsOf(m[3]), kids: [] };
    top.kids.push(node);
    if (!m[4] && !VOID.has(tag)) stack.push(node);
  }
  return root;
}

const cls = (n) => ` ${n.attrs?.class ?? ''} `;
const has = (n, c) => cls(n).includes(` ${c} `);
const textOf = (n) => (n.text !== undefined ? n.text : DROP.has(n.tag) ? '' : n.kids.map(textOf).join(''));
const isBlock = (n) => Boolean(n.tag) && BLOCK.has(n.tag);
// Hidden until a script shows it, and only for some readers (the alpha guide's invite): left out. A guide's steps for
// one device or another (data-when) are kept, all of them, and so are an example's other languages (<pre hidden>).
const unseen = (n) => n.attrs && 'hidden' in n.attrs && n.tag !== 'pre' && !('data-when' in n.attrs);

/** Words in a line: whitespace folded, emphasis and code marked, links made whole against [origin]. */
function inline(nodes, ctx) {
  let out = '';
  for (const n of nodes) {
    if (n.text !== undefined) { out += n.text.replace(/\s+/g, ' '); continue; }
    if (DROP.has(n.tag) || unseen(n)) continue;
    const inner = () => inline(n.kids, ctx);
    const wrap = (mark) => { const t = inner(); const s = t.trim(); return s ? `${t.match(/^\s*/)[0]}${mark}${s}${mark}${t.match(/\s*$/)[0]}` : t; };
    switch (n.tag) {
      case 'b': case 'strong': out += wrap('**'); break;
      case 'i': case 'em': out += wrap('*'); break;
      case 's': case 'del': out += wrap('~~'); break;
      case 'code': case 'kbd': { const t = textOf(n).replace(/\s+/g, ' '); out += t.includes('`') ? `\`\` ${t} \`\`` : `\`${t}\``; break; }
      case 'br': out += ctx.cell ? ' ' : '\n'; break;
      case 'img': out += n.attrs.alt ? `[${n.attrs.alt}]` : ''; break;
      case 'a': {
        const t = inner().trim();
        const href = n.attrs.href ?? '';
        if (!href || !t) { out += t; break; }
        out += `[${t}](${href.startsWith('/') ? ctx.origin + href : href.startsWith('#') ? ctx.page + href : href})`;
        break;
      }
      case 'span':
        if (has(n, 'ui-path')) out += wrap('**');
        else if (has(n, 'badge')) { const t = inner().trim(); out += t ? ` (${t})` : ''; }
        else out += inner();
        break;
      default:
        out += isBlock(n) ? ` ${inline(n.kids, ctx)} ` : inner();
    }
  }
  return out;
}

const indent = (text, first, rest) => text.split('\n').map((l, i) => (i ? (l ? rest + l : l) : first + l)).join('\n');

/** Block-level children as Markdown blocks (an array of strings, joined by blank lines). */
function blocks(nodes, ctx) {
  const out = [];
  let run = [];
  const flush = () => {
    const t = inline(run, ctx).replace(/[ \t]+\n/g, '\n').replace(/\n[ \t]+/g, '\n').replace(/ {2,}/g, ' ').trim();
    if (t) out.push(t);
    run = [];
  };
  for (const n of nodes) {
    if (n.text !== undefined || !isBlock(n)) { run.push(n); continue; }
    flush();
    const b = block(n, ctx);
    if (b) out.push(b);
  }
  flush();
  return out;
}

function table(n, ctx) {
  const rows = [];
  const walk = (x) => { for (const k of x.kids ?? []) { if (k.tag === 'tr') rows.push(k); else if (k.tag && k.tag !== 'table') walk(k); } };
  walk(n);
  const cells = rows.map((r) => r.kids.filter((k) => k.tag === 'td' || k.tag === 'th').map((c) => inline(c.kids, { ...ctx, cell: true }).replace(/\s+/g, ' ').trim().replace(/\|/g, '\\|')));
  const width = Math.max(0, ...cells.map((r) => r.length));
  if (!width) return '';
  const line = (r) => `| ${[...r, ...Array(width - r.length).fill('')].join(' | ')} |`;
  return [line(cells[0]), `|${' --- |'.repeat(width)}`, ...cells.slice(1).map(line)].join('\n');
}

// A question's answers (the alpha guide's <div class="choices" data-q="device"> of buttons), by question and value.
const choiceText = (b) => b.kids.map((k) => (k.tag === 'small' ? ` (${textOf(k).trim()})` : textOf(k))).join('').replace(/\s+/g, ' ').trim();
function choicesOf(root) {
  const out = {};
  const walk = (n) => {
    if (!n.kids) return;
    if (n.attrs?.['data-q']) for (const b of n.kids) if (b.tag === 'button' && b.attrs['data-v'] !== undefined) (out[n.attrs['data-q']] ??= {})[b.attrs['data-v']] = choiceText(b);
    n.kids.forEach(walk);
  };
  walk(root);
  return out;
}
// Who a piece shown by the answers (data-when="device=mac device=iphone sms=default") is for, in the answers' words:
// one question's values are any of them, different questions all of them.
function whenLabel(when, choices) {
  const by = new Map();
  for (const c of when.split(/\s+/).filter(Boolean)) {
    const [q, v = ''] = c.split('=');
    if (!by.has(q)) by.set(q, []);
    by.get(q).push(v ? (choices[q]?.[v] ?? v) : 'nothing yet');
  }
  return [...by.values()].map((vs) => (vs.length > 1 ? `${vs.slice(0, -1).join(', ')} or ${vs.at(-1)}` : vs[0])).join(', and ');
}

function block(n, ctx) {
  const all = () => blocks(n.kids, ctx).join('\n\n');
  if (DROP.has(n.tag) || unseen(n)) return '';
  if (n.attrs?.['data-q']) return n.kids.filter((b) => b.tag === 'button').map((b) => `- ${choiceText(b)}`).join('\n');
  if (n.attrs?.['data-when'] !== undefined && !ctx.when) {
    const body = blocks(n.kids, { ...ctx, when: true }).join('\n\n');
    return body ? `*If you answered ${whenLabel(n.attrs['data-when'], ctx.choices ?? {})}:*\n\n${body}` : '';
  }
  if (has(n, 'code-langs') || has(n, 'prevnext') || has(n, 'toc')) return '';
  switch (n.tag) {
    case 'h1': case 'h2': case 'h3': case 'h4': case 'h5': case 'h6': {
      const t = inline(n.kids, ctx).replace(/\s+/g, ' ').trim();
      if (!t) return '';
      return ctx.inList ? `**${t}**` : `${'#'.repeat(Math.min(6, +n.tag[1] + (ctx.shift ?? 0)))} ${t}`;
    }
    case 'hr': return '---';
    case 'pre': {
      const lang = n.attrs['data-lang'] ?? (/language-([a-z0-9]+)/.exec(cls(n)) ?? /language-([a-z0-9]+)/.exec(cls(n.kids.find((k) => k.tag === 'code') ?? {})) ?? [])[1] ?? '';
      const code = textOf(n).replace(/^\n/, '').replace(/\s+$/, '');
      const fence = code.includes('```') ? '````' : '```';
      return `${fence}${lang}\n${code}\n${fence}`;
    }
    case 'table': return table(n, ctx);
    case 'ul': case 'ol': {
      const items = n.kids.filter((k) => k.tag === 'li');
      return items.map((li, i) => {
        const mark = n.tag === 'ol' ? `${i + 1}. ` : '- ';
        const body = blocks(li.kids, { ...ctx, inList: true }).join('\n\n');
        return indent(body, mark, ' '.repeat(mark.length));
      }).filter((s) => s.trim()).join('\n');
    }
    case 'figure': {
      const cap = n.kids.find((k) => k.tag === 'figcaption');
      const caption = cap ? inline(cap.kids, ctx).replace(/\s+/g, ' ').trim() : '';
      // A drawing of the app (the mock tags): its caption alone.
      if (has(n, 'mock')) return caption ? `*Picture of the app: ${caption}*` : '';
      return blocks(n.kids, ctx).join('\n\n');
    }
    case 'figcaption': { const t = inline(n.kids, ctx).replace(/\s+/g, ' ').trim(); return t ? `*${t}*` : ''; }
    case 'aside': case 'blockquote': {
      // A note (<note> in the docs): its title, then what it says, as one quote.
      const box = has(n, 'note') ? n.kids.find((k) => k.tag === 'div') : null;
      const title = box?.kids.find((k) => k.tag === 'b');
      const rest = box ? blocks(box.kids.filter((k) => k !== title), ctx) : null;
      const named = title ? inline(title.kids, ctx).trim() : '';
      if (title && rest) rest[0] = `**${named}${/[.!?:]$/.test(named) ? '' : '.'}** ${rest[0] ?? ''}`.trim();
      const body = rest ? rest.join('\n\n') : all();
      return body ? body.split('\n').map((l) => (l ? `> ${l}` : '>')).join('\n') : '';
    }
    case 'summary': case 'dt': { const t = inline(n.kids, ctx).replace(/\s+/g, ' ').trim(); return t ? `**${t}**` : ''; }
    default: return all();
  }
}

/** [html] (a page's body) as Markdown. [origin] makes /links whole; [page] is the page's own address, for #links. */
export function htmlToMarkdown(html, { origin = '', page = '', shift = 0 } = {}) {
  const root = parse(html);
  return blocks(root.kids, { origin, page, shift, choices: choicesOf(root) }).join('\n\n').replace(/\n{3,}/g, '\n\n').trim();
}
