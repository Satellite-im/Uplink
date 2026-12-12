import { beforeEach, describe, expect, it } from 'vitest';
import { capture } from '../src/ghost/cookies.ts';
import { dropAll, dropOld, dropTokens, fingerprint, forgetSynced, heldTokens, keepToken, rememberSynced, resume, stop, stopped, syncedPrints } from '../src/ghost/held.ts';
import { SERVICES } from '../src/ghost/services.ts';

// What the extension keeps of the services, and where (src/ghost/held.ts; the Stage 1 security baseline, 2026-12-01):
// tokens in memory alone, a hash of what was synced and never the cookies, and nothing of either left after sign-out.

/** chrome.storage's two areas as plain maps, and the cookies the browser holds, by domain. */
function standIn(cookies: Record<string, chrome.cookies.Cookie[]> = {}) {
  const area = () => {
    const kept = new Map<string, unknown>();
    return {
      kept,
      async get(key: string) {
        return kept.has(key) ? { [key]: structuredClone(kept.get(key)) } : {};
      },
      async set(items: Record<string, unknown>) {
        for (const [k, v] of Object.entries(items)) kept.set(k, structuredClone(v));
      },
      async remove(keys: string | string[]) {
        for (const k of Array.isArray(keys) ? keys : [keys]) kept.delete(k);
      },
    };
  };
  const local = area();
  const session = area();
  (globalThis as unknown as { chrome: unknown }).chrome = {
    storage: { local, session },
    cookies: { getAll: async ({ domain }: { domain: string }) => cookies[domain] ?? [] },
  };
  return { local: local.kept, session: session.kept };
}

const cookie = (name: string, value: string) => ({ name, value }) as chrome.cookies.Cookie;

describe('the tokens', () => {
  let held: ReturnType<typeof standIn>;
  beforeEach(() => {
    held = standIn();
  });

  it('are kept in memory (chrome.storage.session), never on disk', async () => {
    expect(await keepToken('discord', 'a'.repeat(40))).toBe(true);
    expect(await keepToken('discord', 'a'.repeat(40))).toBe(false);
    expect(await keepToken('slack', 'xoxc-1')).toBe(true);
    expect(await heldTokens()).toEqual({ discord: 'a'.repeat(40), slack: 'xoxc-1' });
    expect([...held.local.keys()]).toEqual([]);
  });

  it('are let go of one at a time (Forget), or all at once (Sign out)', async () => {
    await keepToken('discord', 'a'.repeat(40));
    await keepToken('slack', 'xoxc-1');
    await dropTokens('discord');
    expect(await heldTokens()).toEqual({ slack: 'xoxc-1' });
    await dropTokens('nobody');
    await dropAll();
    expect(await heldTokens()).toEqual({});
  });

  it('ride with the cookies they belong to', async () => {
    standIn({ '.slack.com': [cookie('d', 'cookie-d')] });
    const slack = SERVICES.find((s) => s.id === 'slack')!;
    expect((await capture(slack)).ready).toBe(false);
    await keepToken('slack', 'xoxc-1');
    expect(await capture(slack)).toEqual({ cookies: { d: 'cookie-d', token: 'xoxc-1' }, ready: true, missing: [] });
  });
});

describe('what was synced', () => {
  let held: ReturnType<typeof standIn>;
  beforeEach(() => {
    held = standIn();
  });

  it('is kept as a hash of the cookies, which says nothing of them', async () => {
    const cookies = { sessionid: 'secret-session', csrftoken: 'secret-csrf' };
    await rememberSynced({ instagram: { cookies } });
    const prints = await syncedPrints();
    expect(prints.instagram).toMatch(/^[0-9a-f]{64}$/);
    expect(JSON.stringify([...held.local.entries()])).not.toContain('secret');
    // The same cookies in another order are the same; any change is another.
    expect(fingerprint({ csrftoken: 'secret-csrf', sessionid: 'secret-session' })).toBe(prints.instagram);
    expect(fingerprint({ ...cookies, sessionid: 'secret-session2' })).not.toBe(prints.instagram);
    await forgetSynced('instagram');
    expect(await syncedPrints()).toEqual({});
  });

  it('what 0.2.2 left on disk (the tokens, and the cookies themselves) is removed', async () => {
    held.local.set('tokens', { discord: 'a'.repeat(40) });
    held.local.set('synced-prints', { instagram: 'sessionid=secret-session' });
    held.local.set('ghost-session', { v: 1 });
    await dropOld();
    expect([...held.local.keys()]).toEqual(['ghost-session']);
  });
});

describe('stopped', () => {
  beforeEach(() => {
    standIn();
  });

  it('a service stopped stays stopped until it is synced again by a press, and sign-out forgets the lot', async () => {
    await stop('discord');
    await stop('twitter');
    expect(await stopped()).toEqual(new Set(['discord', 'twitter']));
    await resume(['discord', 'instagram']);
    expect(await stopped()).toEqual(new Set(['twitter']));
    (globalThis as unknown as { chrome: { storage: { local: { set(i: object): Promise<void>; get(k: string): Promise<object> } } } }).chrome.storage.local.set({ 'blob-seen': { '0xabc': 3 } });
    await dropAll();
    expect(await stopped()).toEqual(new Set());
    // The note of the newest blob seen names the account: gone with the rest (audit of 2026-12-11).
    expect(await (globalThis as unknown as { chrome: { storage: { local: { get(k: string): Promise<object> } } } }).chrome.storage.local.get('blob-seen')).toEqual({});
  });
});
