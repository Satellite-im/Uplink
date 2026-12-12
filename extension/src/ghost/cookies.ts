// Reading a signed-in browser's cookies for a service, through chrome.cookies (the `cookies` permission plus host
// access to the service's domains). chrome.cookies returns httpOnly cookies — xs, sessionid, li_at and the rest that
// document.cookie cannot see — which is exactly why the capture has to happen in the extension, not a page script.
import { heldTokens } from './held.ts';
import type { Service } from './services.ts';

export interface Capture {
  cookies: Record<string, string>;
  /** True when every `needed` cookie is present: the service is signed in and worth syncing. */
  ready: boolean;
  /** Which `needed` cookies are missing (empty when ready). */
  missing: string[];
}

/** One domain's cookies, name -> value. A name set both for the domain itself and for a host under it is the
 *  domain's own: a sub-site's cookie does not stand in for the site's. */
async function cookiesOfDomain(domain: string, storeId?: string): Promise<Record<string, string>> {
  let got: chrome.cookies.Cookie[] = [];
  try {
    got = await chrome.cookies.getAll(storeId ? { domain, storeId } : { domain });
  } catch {
    got = [];
  }
  const base = domain.replace(/^\./, '');
  const out: Record<string, string> = {};
  const own = new Set<string>();
  for (const c of got) {
    if (!c.value) continue;
    const mine = (c.domain ?? '').replace(/^\./, '') === base;
    if (own.has(c.name) && !mine) continue;
    out[c.name] = c.value;
    if (mine) own.add(c.name);
  }
  return out;
}

/**
 * The cookies of a service to sync, name -> value: the ones its helper takes ([Service.optional]), or every one where
 * the service names none.
 *
 * A service with two domains (Messenger: messenger.com and facebook.com) is read from one of them, the last that
 * holds every needed cookie, so one account's `xs` is never paired with another's `c_user`. Where no single domain
 * is signed in, the domains are merged as before (later wins), which then shows as not ready.
 */
export async function readCookies(service: Service, storeId?: string): Promise<Record<string, string>> {
  const perDomain: Record<string, string>[] = [];
  for (const domain of service.domains) perDomain.push(await cookiesOfDomain(domain, storeId));
  const needed = service.needed.filter((n) => n !== 'token');
  const whole = [...perDomain].reverse().find((m) => needed.every((n) => n in m));
  const all: Record<string, string> = whole ?? Object.assign({}, ...perDomain);
  if (!service.optional) return all;
  const keep = new Set([...service.needed, ...service.optional]);
  return Object.fromEntries(Object.entries(all).filter(([name]) => keep.has(name)));
}

/** What a capture of `service` holds now; from the cookie store [storeId] (a private window's) where given. */
export async function capture(service: Service, storeId?: string): Promise<Capture> {
  const cookies = await readCookies(service, storeId);
  // Discord's and Slack's token, seen in their own requests (held.ts, in memory), rides with the cookies as `token`.
  if (service.token && !storeId) {
    const token = (await heldTokens())[service.id];
    if (token) cookies.token = token;
  }
  const missing = service.needed.filter((n) => !(n in cookies) || cookies[n] === '');
  return { cookies, ready: missing.length === 0, missing };
}
