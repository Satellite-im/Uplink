/* What the site's pages share (/pages.css beside it): the phone's menu, the header's menus, the Partners form, and
   where links from the one-page site now go. */
(() => {
  'use strict';
  // The pages, on a narrow screen.
  const burger = document.querySelector('.pv-burger'), drawer = document.getElementById('pv-drawer');
  if (burger && drawer) burger.addEventListener('click', () => {
    drawer.hidden = !drawer.hidden;
    burger.setAttribute('aria-expanded', String(!drawer.hidden));
  });

  // Three menus: one open at a time, shut by a click elsewhere or Escape.
  const groups = [...document.querySelectorAll('.pv-mega-g')];
  const shut = (but) => { for (const g of groups) if (g !== but) { g.classList.remove('is-open'); g.querySelector('button').setAttribute('aria-expanded', 'false'); } };
  for (const g of groups) {
    const b = g.querySelector('button');
    b.addEventListener('click', (e) => { e.stopPropagation(); shut(g); b.setAttribute('aria-expanded', String(g.classList.toggle('is-open'))); });
    g.addEventListener('mouseenter', () => { if (matchMedia('(hover: hover)').matches) { shut(g); g.classList.add('is-open'); } });
    g.addEventListener('mouseleave', () => { if (matchMedia('(hover: hover)').matches) g.classList.remove('is-open'); });
  }
  if (groups.length) {
    document.addEventListener('click', () => shut(null));
    document.addEventListener('keydown', (e) => { if (e.key === 'Escape') shut(null); });
  }

  // The tour: one of the site's animated sections at a time. A section shown for the first time is measured then
  // (its own script begins as it comes into view), so the window is told it changed size.
  const tabs = [...document.querySelectorAll('.pv-tabs [data-tab]')];
  for (const t of tabs) t.addEventListener('click', () => {
    for (const o of tabs) o.setAttribute('aria-selected', String(o === t));
    for (const p of document.querySelectorAll('.pv-tab-panel')) p.hidden = p.dataset.panel !== t.dataset.tab;
    dispatchEvent(new Event('resize'));
  });

  // Partners: the request goes to the site's own server (tool/deploy-partners.mjs), which files it on the Notion board
  // "Uplink Partnership Requests". Nothing is kept in the page.
  const form = document.querySelector('.pv-form');
  if (form) form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const said = form.querySelector('.pv-form-said'), button = form.querySelector('button[type=submit]');
    const missing = [...form.querySelectorAll('[required]')].find((f) => !f.value.trim());
    if (missing) { missing.focus(); said.textContent = 'Please fill in your name, email and what you have in mind.'; return; }
    const email = form.elements.email;
    if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email.value.trim())) { email.focus(); said.textContent = 'That email address doesn’t look right.'; return; }
    const body = Object.fromEntries(['name', 'org', 'email', 'kind', 'what', 'website'].map((n) => [n, form.elements[n].value.trim()]));
    button.disabled = true; said.textContent = 'Sending…';
    try {
      const res = await fetch('/partners/send', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
      if (res.status === 429) said.textContent = 'That’s a lot of requests from here: please try again in an hour.';
      else if (!res.ok) throw new Error(String(res.status));
      else { form.reset(); said.textContent = 'Thank you. We have your request and will write back to the address you gave.'; }
    } catch {
      said.textContent = 'That didn’t send. Please try again in a minute, or reach us on X.';
    }
    button.disabled = false;
  });

  // Links from before the site had pages (uplinkmessenger.com/#calls): each section's new address.
  const MOVED = { calls: '/calls/', inbox: '/inbox/', blends: '/inbox/#blends', desktop: '/desktop/', security: '/security/', privacy: '/security/#privacy', relays: '/relays/', provenance: '/provenance/', get: '/download/' };
  const hash = location.hash.slice(1);
  if (location.pathname === '/' && MOVED[hash] && !document.getElementById(hash)) location.replace(MOVED[hash]);
})();
