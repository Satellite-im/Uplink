/* The site's visits, to PostHog (Matt, 2026-12-03: "Set up PostHog analytics on Uplink's marketing website"): the same
   project as the app (lib/analytics/analytics.dart), told apart by `site: 'marketing'` on every event.

   Written here rather than loading posthog-js, so nothing is captured that isn't named below: no autocapture, no
   session recording, no cookies, nothing typed into a field. What it sends:
   - $pageview for each page: the address without its #fragment (a deal room's or an invite's key lives there) and
     without its query beyond utm_* and ref, with a username or a circle's word in the path put as * (/add/*, /c/*);
     the referring page as its origin and path only.
   - site_download {platform, where}, site_relay_download {kind, file, where}, site_web_app_open {where}, site_docs_click {where}, site_outbound {domain}: a
     click on such a link, found by its address alone.
   - Whatever a page's own script names with window.uplinkStats(event, props): the newsletter card's outcome (never the
     address), a deal room's opening (never its id, title, sender or files' names).
   A browser that asks not to be tracked (Do Not Track, Global Privacy Control) sends nothing. A visitor is a random id
   kept in this browser (localStorage), a visit a random id kept for the tab (sessionStorage); PostHog keeps no person
   for either ($process_person_profile false), and reads a country from the address the request came from.
   On a computer's own copy of the site (localhost) nothing is sent unless localStorage['uplink-stats'] is 'on'. */
(() => {
  'use strict';
  const KEY = 'phc_kGQPk7UDejaTyycL4yAefxh6qioECypVHuC8pNnMkMRj';
  const URL_ = 'https://us.i.posthog.com/batch/';
  const noop = () => {};
  const nav = navigator;
  const dnt = nav.doNotTrack === '1' || window.doNotTrack === '1' || nav.msDoNotTrack === '1' || nav.globalPrivacyControl === true;
  const local = /^(localhost|127\.0\.0\.1|\[::1\])$/.test(location.hostname);
  let on = !dnt;
  try { if (local) on = on && localStorage.getItem('uplink-stats') === 'on'; } catch (_) { on = false; }
  if (!on) { window.uplinkStats = noop; return; }

  // A UUID of version 7 (the time first), which PostHog asks of a session's id.
  const uuid7 = () => {
    const b = crypto.getRandomValues(new Uint8Array(16));
    let t = Date.now();
    for (let i = 5; i >= 0; i--) { b[i] = t % 256; t = Math.floor(t / 256); }
    b[6] = (b[6] & 0x0f) | 0x70;
    b[8] = (b[8] & 0x3f) | 0x80;
    const h = [...b].map((x) => x.toString(16).padStart(2, '0')).join('');
    return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
  };
  const kept = (store, name) => {
    try {
      let v = store.getItem(name);
      if (!v) { v = uuid7(); store.setItem(name, v); }
      return v;
    } catch (_) { return uuid7(); }
  };
  const visitor = kept(localStorage, 'uplink-visitor');
  // A visit ends after 30 minutes without a page or a click, as PostHog's own sessions do.
  const session = (() => {
    try {
      const last = Number(sessionStorage.getItem('uplink-visit-at') || 0);
      if (Date.now() - last > 30 * 60 * 1000) sessionStorage.removeItem('uplink-visit');
      sessionStorage.setItem('uplink-visit-at', String(Date.now()));
    } catch (_) {}
    return kept(sessionStorage, 'uplink-visit');
  })();

  // The path with what names a person or a circle taken out.
  const path = (p) => p.replace(/^\/add\/[^/]+\/?$/, '/add/*').replace(/^\/c\/[^/]+\/?$/, '/c/*');
  const query = new URLSearchParams(location.search);
  const campaign = {};
  for (const k of ['utm_source', 'utm_medium', 'utm_campaign', 'utm_content', 'utm_term', 'ref']) {
    const v = query.get(k);
    if (v) campaign[k] = v.slice(0, 100);
  }
  const shownQuery = new URLSearchParams(campaign).toString();
  const pathname = path(location.pathname);
  const here = `${location.origin}${pathname}${shownQuery ? `?${shownQuery}` : ''}`;
  const ref = (() => {
    try {
      if (!document.referrer) return null;
      const r = new URL(document.referrer);
      return { url: `${r.origin}${r.origin === location.origin ? path(r.pathname) : r.pathname}`, host: r.host };
    } catch (_) { return null; }
  })();
  const ua = nav.userAgent;
  const os = /android/i.test(ua) ? 'Android' : /iphone|ipad|ipod/i.test(ua) ? 'iOS' : /mac os x/i.test(ua) ? 'Mac OS X' : /windows/i.test(ua) ? 'Windows' : /cros/i.test(ua) ? 'Chrome OS' : /linux/i.test(ua) ? 'Linux' : 'Other';
  const browser = /edg\//i.test(ua) ? 'Microsoft Edge' : /opr\//i.test(ua) ? 'Opera' : /firefox\//i.test(ua) ? 'Firefox' : /chrome\//i.test(ua) ? 'Chrome' : /safari\//i.test(ua) ? 'Safari' : 'Other';
  const device = /ipad|tablet/i.test(ua) ? 'Tablet' : /mobi|android|iphone/i.test(ua) ? 'Mobile' : 'Desktop';

  const base = () => ({
    distinct_id: visitor,
    $session_id: session,
    $process_person_profile: false,
    $lib: 'uplink-site',
    site: 'marketing',
    $current_url: here,
    $host: location.host,
    $pathname: pathname,
    $referrer: ref ? ref.url : '$direct',
    $referring_domain: ref ? ref.host : '$direct',
    $os: os,
    $browser: browser,
    $device_type: device,
    $screen_width: screen.width,
    $screen_height: screen.height,
    $viewport_width: innerWidth,
    $viewport_height: innerHeight,
    ...campaign,
  });

  const send = (event, props) => {
    try { sessionStorage.setItem('uplink-visit-at', String(Date.now())); } catch (_) {}
    const body = JSON.stringify({ api_key: KEY, batch: [{ event, uuid: uuid7(), timestamp: new Date().toISOString(), properties: { ...base(), ...props } }] });
    // keepalive (and text/plain, which needs no preflight), so a click that leaves the page still arrives.
    try {
      fetch(URL_, { method: 'POST', body, keepalive: true, headers: { 'Content-Type': 'text/plain' }, credentials: 'omit' }).catch(noop);
    } catch (_) {
      try { nav.sendBeacon(URL_, new Blob([body], { type: 'text/plain' })); } catch (_) {}
    }
  };
  // For a page's own script. Only short plain values pass, and nothing under a name that could hold an address.
  window.uplinkStats = (event, props = {}) => {
    if (!/^site_[a-z_]+$/.test(event)) return;
    const clean = {};
    for (const [k, v] of Object.entries(props)) {
      if (!/^[a-z_]+$/.test(k) || /mail|name|title|id$|url|key/.test(k)) continue;
      if (typeof v === 'number' || typeof v === 'boolean') clean[k] = v;
      else if (typeof v === 'string' && !v.includes('@')) clean[k] = v.slice(0, 60);
    }
    send(event, clean);
  };

  send('$pageview', {});

  // Clicks on links, by address alone.
  const FILES = [
    [/\/(ghost-messaging|uplink)\.apk$/, 'android'],
    [/\/(ghost-messaging|uplink)-mac\.(dmg|zip)$/, 'mac'],
    [/\/(ghost-messaging|uplink)-setup\.exe$/, 'windows'],
    [/\/(ghost-messaging|uplink)-linux\.deb$/, 'linux'],
    [/\/(ghost-messaging|uplink)-linux-x64\.tar\.gz$/, 'linux-tar'],
    [/\/(ghost-messaging|uplink)-keys\.zip$/, 'extension'],
  ];
  // Uplink Relay (docs/host-relay): an event of its own, so the "get Uplink" funnel counts the app alone.
  const RELAY_FILES = [
    [/\/uplink-relay-mac\.dmg$/, 'mac'],
    [/\/uplink-relay-server-(macos-arm64|linux-x64|linux-arm64)\.(zip|tar\.gz)$/, 'server'],
  ];
  // Where on the page: the hero's button, the footer's, a docs page, or elsewhere.
  const where = (a) => (a.closest('.hero') ? 'hero' : a.closest('#press') ? 'press' : a.closest('footer') ? 'footer' : a.closest('[data-getit]') ? 'getit' : location.pathname.startsWith('/docs') ? 'docs' : 'page');
  document.addEventListener('click', (e) => {
    const a = e.target instanceof Element && e.target.closest('a[href]');
    if (!a) return;
    let u;
    try { u = new URL(a.href, location.href); } catch (_) { return; }
    const w = where(a);
    const main = a.classList.contains('getit-main');
    if (u.origin === location.origin || /(^|\.)(gogho\.st|satellite\.im)$/.test(u.hostname)) {
      const file = FILES.find(([re]) => re.test(u.pathname));
      if (file) return send('site_download', { platform: file[1], where: w, main });
      const relay = RELAY_FILES.find(([re]) => re.test(u.pathname));
      if (relay) return send('site_relay_download', { kind: relay[1], file: u.pathname.slice(1, 60), where: w });
      if (/^\/app(\/|$)/.test(u.pathname)) return send('site_web_app_open', { where: w, main });
      if (/^\/docs(\/|$)/.test(u.pathname) && !location.pathname.startsWith('/docs')) return send('site_docs_click', { where: w, to: u.pathname.slice(0, 60) });
      return;
    }
    if (/^https?:$/.test(u.protocol)) send('site_outbound', { domain: u.hostname, where: w });
  }, { capture: true });
})();
