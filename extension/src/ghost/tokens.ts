// Reading Discord's and Slack's sign-in token out of one of their requests (background.ts registers the listeners).
// A token counts only when the request was begun by the service's own pages: the listener sees every request to the
// service's API that the browser lets the extension see, and one begun elsewhere (a link, a form, another site's
// script) could carry a token that is not the person's, which would then be synced as theirs.
import type { Service } from './services.ts';

/** What of a webRequest's details is read. `initiator` is Chrome's; `originUrl` / `documentUrl` are Firefox's. */
export interface Seen {
  url: string;
  initiator?: string;
  originUrl?: string;
  documentUrl?: string;
  requestHeaders?: { name: string; value?: string }[];
  requestBody?: { formData?: Record<string, unknown[]> } | null;
}

/** Whether `host` is one of `service`'s own (its cookie domains: ".slack.com" is slack.com and what is under it). */
export function hostOfService(service: Service, host: string): boolean {
  const h = host.toLowerCase();
  return service.domains.some((d) => {
    const base = d.replace(/^\./, '').toLowerCase();
    return h === base || h.endsWith(`.${base}`);
  });
}

/** Whether the request was begun by one of `service`'s own https pages. One with no known beginner is not. */
export function fromService(service: Service, seen: Seen): boolean {
  const from = seen.initiator ?? seen.originUrl ?? seen.documentUrl;
  if (!from) return false;
  try {
    const u = new URL(from);
    return u.protocol === 'https:' && hostOfService(service, u.hostname);
  } catch {
    return false;
  }
}

/** The person's token in a request to `service`, or undefined: none, not theirs in form, or not begun by the service. */
export function tokenIn(service: Service, seen: Seen): string | undefined {
  const t = service.token;
  if (!t || !fromService(service, seen)) return undefined;
  if (t.from === 'header') {
    const value = seen.requestHeaders?.find((h) => h.name.toLowerCase() === 'authorization')?.value?.trim();
    // A user token is one word; "Bearer …" and "Bot …" are an app's, not the person's.
    return value && !value.includes(' ') && value.length > 30 ? value : undefined;
  }
  const field = seen.requestBody?.formData?.token?.[0];
  const value = (typeof field === 'string' ? field : undefined) ?? new URL(seen.url).searchParams.get('token') ?? undefined;
  return value && /^xox[cp]-/.test(value) ? value : undefined;
}

/** Whether a message's sender is one of the extension's own pages: its id, and an address under its own root (a
 * content script, were one ever added, has the extension's id and the web page's address). */
export function ownPage(sender: { id?: string; url?: string }, id: string, root: string): boolean {
  return sender.id === id && (sender.url === undefined || sender.url.startsWith(root));
}
