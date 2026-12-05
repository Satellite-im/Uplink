/* A deal room's link, opened in the browser (site/d/index.html; relay/lib/shares.dart; lib/files/deal_link.dart).

   The link is satellite.im/d/#<id>.<key>, or #<id>.<key>@<host> for a link made on another relay. <key> is 32 bytes in
   base64url: the description of the link (its files' names, sizes and keys) and every view's record are sealed with
   it (AES-256-GCM, a fresh 12-byte nonce before each, bound to words of their own). Each file is sealed in chunks as a
   Files space seals it (lib/net/file_seal.dart): nonce = the file's 8 bytes then the chunk's number, bound to
   "ghost-file v1", the blob's id, the chunk's number and whether it is the last. */
(() => {
  'use strict';
  const $ = (id) => document.getElementById(id);
  const enc = new TextEncoder(), dec = new TextDecoder();
  const MANIFEST_AAD = enc.encode('uplink-share v1'), VIEW_AAD = enc.encode('uplink-share view v1'), FILE_LABEL = enc.encode('ghost-file v1');

  const b64 = (s) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((s.length + 3) % 4)), (c) => c.charCodeAt(0));
  const tob64 = (u) => btoa(String.fromCharCode(...u));
  const unhex = (h) => Uint8Array.from(h.match(/../g) || [], (x) => parseInt(x, 16));
  const be32 = (n) => [(n >>> 24) & 255, (n >>> 16) & 255, (n >>> 8) & 255, n & 255];
  const cat = (...parts) => { const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0)); let at = 0; for (const p of parts) { out.set(p, at); at += p.length; } return out; };
  const size = (n) => n < 1024 ? `${n} B` : n < 1048576 ? `${(n / 1024).toFixed(0)} KB` : n < 1073741824 ? `${(n / 1048576).toFixed(1)} MB` : `${(n / 1073741824).toFixed(2)} GB`;

  const say = (title, sub, err) => { $('title').textContent = title; $('sub').textContent = sub; $('sub').classList.toggle('err', !!err); };
  // How the link opened, and what was looked at, by kind alone: never the link's id, key, title, sender or files'
  // names, nor the viewer's name or email (site/stats.js, which may not have loaded yet: it is deferred too).
  const stat = (event, props) => { const go = () => { try { window.uplinkStats && window.uplinkStats(event, props); } catch (_) {} }; if (window.uplinkStats) go(); else addEventListener('DOMContentLoaded', go, { once: true }); };

  const m = /^#([0-9a-f]{32})\.([A-Za-z0-9_-]{43})(?:@([a-z0-9.-]+(?::\d{1,5})?))?$/.exec(location.hash);
  if (!m) { stat('site_deal_open', { result: 'incomplete' }); return say('This link is incomplete', 'Ask whoever shared it to send it again, all of it.', true); }
  const [, id, keyText, host] = m;
  // A relay on this computer (a try of a relay of one's own) is plain http; any other, https.
  const base = `${host ? `${/^(127\.0\.0\.1|localhost)(:|$)/.test(host) ? 'http' : 'https'}://${host}` : location.origin}/share/${id}`;
  // Not kept in the address bar's history beyond this page.
  let key, manifest, viewer = null;

  const open = async (sealed, aad) => {
    const all = b64(sealed);
    return new Uint8Array(await crypto.subtle.decrypt({ name: 'AES-GCM', iv: all.slice(0, 12), additionalData: aad }, key, all.slice(12)));
  };
  const seal = async (plain, aad) => {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    return tob64(cat(iv, new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: aad }, key, plain))));
  };

  const view = async (f) => {
    try {
      const v = await seal(enc.encode(JSON.stringify({ n: viewer?.n || '', e: viewer?.e || '', f, ua: navigator.userAgent.slice(0, 160) })), VIEW_AAD);
      await fetch(`${base}/view`, { method: 'POST', body: JSON.stringify({ v }), headers: { 'content-type': 'application/json' }, keepalive: true });
    } catch (_) {}
  };

  // One file, fetched whole and opened a chunk at a time.
  const fetchFile = async (f, onProgress) => {
    const res = await fetch(`${base}/blob/${f.b}`);
    if (res.status === 410) throw new Error('This link is no longer open.');
    if (!res.ok) throw new Error('The file couldn\'t be fetched.');
    const reader = res.body.getReader();
    const chunk = f.c || 262144, total = f.z, n = Math.max(1, Math.ceil(total / chunk));
    const fileKey = await crypto.subtle.importKey('raw', b64(f.k), 'AES-GCM', false, ['decrypt']);
    const prefix = b64(f.p), blobId = unhex(f.b);
    const parts = [];
    let buf = new Uint8Array(0), index = 0, done = 0;
    const openOne = async (sealed) => {
      const last = index === n - 1;
      const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: cat(prefix, be32(index)), additionalData: cat(FILE_LABEL, blobId, be32(index), [last ? 1 : 0]) }, fileKey, sealed);
      parts.push(new Uint8Array(plain));
      done += plain.byteLength;
      index++;
      onProgress(done / Math.max(1, total));
    };
    for (;;) {
      const { value, done: end } = await reader.read();
      if (value) buf = cat(buf, value);
      while (index < n) {
        const want = (index < n - 1 ? chunk : total - (n - 1) * chunk) + 16;
        if (buf.length < want) break;
        await openOne(buf.slice(0, want));
        buf = buf.slice(want);
      }
      if (end) break;
    }
    if (index !== n) throw new Error('The file came back cut short.');
    return new Blob(parts, { type: f.m || 'application/octet-stream' });
  };

  // A watermark of the viewer's name, email and the day, tiled across the file.
  const markUrl = () => {
    const words = [viewer?.n, viewer?.e, new Date().toISOString().slice(0, 10)].filter(Boolean).join(' · ');
    const esc = words.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="420" height="220"><text x="20" y="130" transform="rotate(-24 210 110)" font-family="Inter,system-ui,sans-serif" font-size="17" font-weight="600" fill="white">${esc}</text></svg>`;
    return `url("data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}")`;
  };

  let shown = null;
  const show = async (i, button) => {
    const f = manifest.f[i];
    document.querySelectorAll('ul.files button').forEach((b) => b.setAttribute('aria-current', String(b === button)));
    $('view').hidden = false;
    $('v-name').textContent = f.n;
    $('v-save').hidden = true;
    $('v-note').textContent = '';
    const stage = $('stage');
    stage.replaceChildren(Object.assign(document.createElement('p'), { textContent: 'Unsealing… 0%' }));
    if (shown) URL.revokeObjectURL(shown);
    shown = null;
    try {
      const blob = await fetchFile(f, (p) => { if (stage.firstChild?.tagName === 'P') stage.firstChild.textContent = `Unsealing… ${Math.round(p * 100)}%`; });
      const url = shown = URL.createObjectURL(blob);
      const mime = f.m || '';
      let el;
      if (mime.startsWith('image/')) el = Object.assign(document.createElement('img'), { src: url, alt: f.n });
      else if (mime.startsWith('video/') || mime.startsWith('audio/')) el = Object.assign(document.createElement(mime.startsWith('video/') ? 'video' : 'audio'), { src: url, controls: true });
      else if (mime === 'application/pdf') el = Object.assign(document.createElement('iframe'), { src: url, title: f.n });
      else if (mime.startsWith('text/') || /\.(md|txt|csv|json)$/i.test(f.n)) el = Object.assign(document.createElement('pre'), { textContent: await blob.text() });
      else el = Object.assign(document.createElement('p'), { textContent: manifest.dl ? 'This kind of file can\'t be shown here. Download it to open it.' : 'This kind of file can\'t be shown here.' });
      stage.replaceChildren(el);
      if (manifest.wm) {
        const mark = document.createElement('div');
        mark.className = 'mark';
        mark.style.backgroundImage = markUrl();
        stage.appendChild(mark);
      }
      stat('site_deal_file_view', { kind: mime.split('/')[0] || 'other', downloads: !!manifest.dl, watermark: !!manifest.wm });
      if (manifest.dl) Object.assign($('v-save'), { href: url, download: f.n, hidden: false, onclick: () => stat('site_deal_file_save', { kind: mime.split('/')[0] || 'other' }) });
      else $('v-note').textContent = 'Whoever shared this turned downloads off.';
      view(i);
    } catch (e) {
      stage.replaceChildren(Object.assign(document.createElement('p'), { className: 'err', textContent: e.message || 'The file couldn\'t be opened.' }));
    }
  };

  const room = () => {
    $('gate').hidden = true;
    $('room').hidden = false;
    const list = $('files');
    manifest.f.forEach((f, i) => {
      const li = document.createElement('li'), b = document.createElement('button');
      b.type = 'button';
      b.append(Object.assign(document.createElement('span'), { textContent: f.n }), Object.assign(document.createElement('span'), { className: 'size', textContent: size(f.z) }));
      b.addEventListener('click', () => show(i, b));
      li.appendChild(b);
      list.appendChild(li);
    });
    view(-1);
    if (manifest.f.length === 1) show(0, list.querySelector('button'));
  };

  (async () => {
    try {
      key = await crypto.subtle.importKey('raw', b64(keyText), 'AES-GCM', false, ['encrypt', 'decrypt']);
    } catch (_) {
      stat('site_deal_open', { result: 'incomplete' });
      return say('This link is incomplete', 'Ask whoever shared it to send it again, all of it.', true);
    }
    let res;
    try {
      res = await fetch(base, { cache: 'no-store' });
    } catch (_) {
      stat('site_deal_open', { result: 'unreachable' });
      return say('Can\'t reach the files', 'Check your connection and reload the page.', true);
    }
    const j = await res.json().catch(() => ({}));
    if (res.status === 410) stat('site_deal_open', { result: j.gone === 'revoked' ? 'revoked' : 'expired' });
    else if (!res.ok) stat('site_deal_open', { result: 'missing' });
    if (res.status === 410) return say(j.gone === 'revoked' ? 'This link was turned off' : 'This link has run out', 'Ask whoever shared it for a new one.', true);
    if (!res.ok) return say('No such link', 'It may have been removed. Ask whoever shared it for a new one.', true);
    try {
      manifest = JSON.parse(dec.decode(await open(j.manifest, MANIFEST_AAD)));
    } catch (_) {
      stat('site_deal_open', { result: 'unsealable' });
      return say('This link doesn\'t open', 'Part of it may be missing. Ask whoever shared it to send it again.', true);
    }
    document.title = `${manifest.t || 'Shared files'} · Uplink`;
    stat('site_deal_open', { result: 'ok', files: manifest.f.length, watermark: !!manifest.wm, downloads: !!manifest.dl, other_relay: !!host });
    const count = `${manifest.f.length} file${manifest.f.length === 1 ? '' : 's'}`;
    const until = j.expires ? `, open until ${new Date(j.expires).toLocaleString(undefined, { dateStyle: 'medium', timeStyle: 'short' })}` : '';
    say(manifest.t || 'Shared files', `${manifest.from ? `From ${manifest.from} · ` : ''}${count}${until}`);
    if (!manifest.wm) return room();
    const kept = `deal:${id}`;
    try { viewer = JSON.parse(localStorage.getItem(kept) || 'null'); } catch (_) {}
    if (viewer?.n && viewer?.e) return room();
    $('gate').hidden = false;
    $('gate').addEventListener('submit', (e) => {
      e.preventDefault();
      viewer = { n: $('g-name').value.trim(), e: $('g-email').value.trim() };
      if (!viewer.n || !/\S+@\S+\.\S+/.test(viewer.e)) return;
      try { localStorage.setItem(kept, JSON.stringify(viewer)); } catch (_) {}
      room();
    });
  })();
})();
