// What Matt decided on the open findings of the audit of 2026-12-11, each held here: L3 (a kept session moves to this
// build's hub), L4 (a blob that does not open is not written over; a counter rides in it), L5 (only the cookies a
// helper takes, one site's kept together), L9 (the hub's number is 32 bytes).
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { BlobOlder, BlobUnreadable, GhostAccount, counterOf } from '../src/ghost/account.ts';
import { readCookies } from '../src/ghost/cookies.ts';
import { b64, netOpen, netSeal, unb64, unhex, utf8 } from '../src/ghost/crypto.ts';
import { Keeper } from '../src/ghost/keeper.ts';
import { helloBytes, Hub } from '../src/ghost/relay.ts';
import { SERVICES } from '../src/ghost/services.ts';

const ADDRESS = '0x9858EfFD232B4033E47d90003D41EC34EcaEda94';
const KEY = '22'.repeat(32);
const SESSION = { v: 1 as const, hub: 'wss://relay.test/hub', address: ADDRESS, username: 'v', identity: '11'.repeat(32), curlKey: KEY, stay: true };

function standInChrome(cookies: Record<string, Partial<chrome.cookies.Cookie>[]> = {}) {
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
  (globalThis as unknown as { chrome: unknown }).chrome = { storage: { local, session }, cookies: { getAll: async ({ domain }: { domain: string }) => cookies[domain] ?? [] } };
  return { local: local.kept, session: session.kept };
}

/** A hub that keeps one blob, as the relay does, and counts the writes. */
function standInHub(first: string | null, hello = '00'.repeat(32)) {
  const state = { blob: first, writes: 0 };
  class StandIn {
    binaryType = 'blob';
    onmessage?: (e: { data: unknown }) => void;
    onclose?: () => void;
    constructor(readonly url: string) {
      queueMicrotask(() => this.onmessage?.({ data: JSON.stringify({ hello, v2: true }) }));
    }
    send(data: string) {
      const m = JSON.parse(data) as { dir?: string; blob?: string };
      let answer: Record<string, unknown> = { ok: true };
      if (m.dir === 'curl-kept') answer = { dir: m.dir, blob: state.blob };
      if (m.dir === 'curl-keep') {
        state.blob = m.blob!;
        state.writes++;
        answer = { dir: m.dir };
      }
      queueMicrotask(() => this.onmessage?.({ data: JSON.stringify(answer) }));
    }
    close() {
      queueMicrotask(() => this.onclose?.());
    }
  }
  globalThis.WebSocket = StandIn as unknown as typeof WebSocket;
  return state;
}

const seal = async (whole: Record<string, unknown>) => b64(await netSeal(unhex(KEY), utf8(JSON.stringify(whole))));
const open = async (blob: string) => JSON.parse(new TextDecoder().decode((await netOpen(unhex(KEY), unb64(blob)))!)) as Record<string, unknown>;
const acct = () => GhostAccount.fromSession(SESSION);
const entry = (value: string) => ({ cookies: { auth_token: value }, at: 1, from: 'Chrome' });

const real = globalThis.WebSocket;
afterEach(() => {
  globalThis.WebSocket = real;
});

describe('L3: a kept session moves to this build\'s hub', () => {
  it('one kept for another hub is handed back with this one, and kept so', async () => {
    const held = standInChrome();
    held.session.set('ghost-session', { ...SESSION, hub: 'wss://old-hub.test/hub' });
    const got = await Keeper.load('wss://new-hub.test/hub');
    expect(got?.hub).toBe('wss://new-hub.test/hub');
    expect(got?.identity).toBe(SESSION.identity);
    expect((held.session.get('ghost-session') as { hub: string }).hub).toBe('wss://new-hub.test/hub');
    expect((await Keeper.load('wss://new-hub.test/hub'))?.hub).toBe('wss://new-hub.test/hub');
  });
});

describe('L4: the kept blob', () => {
  beforeEach(() => {
    standInChrome();
  });

  it('one that does not open is not written over: the plugin list in it stays', async () => {
    const good = await seal({ v: 1, entries: {}, plugins: ['a', 'b'] });
    const hub = standInHub('AAAA' + good.slice(4));
    await expect(acct().sync({ twitter: entry('x') })).rejects.toBeInstanceOf(BlobUnreadable);
    await expect(acct().forget('twitter')).rejects.toBeInstanceOf(BlobUnreadable);
    expect(hub.writes).toBe(0);
    hub.blob = 'not base64 at all!';
    await expect(acct().sync({ twitter: entry('x') })).rejects.toBeInstanceOf(BlobUnreadable);
    expect(hub.writes).toBe(0);
  });

  it('none kept yet is a first write, and what else the blob holds is kept', async () => {
    const hub = standInHub(null);
    await acct().sync({ twitter: entry('x') });
    expect(await open(hub.blob!)).toEqual({ v: 1, entries: { twitter: entry('x') }, n: 1 });
    hub.blob = await seal({ v: 1, entries: {}, plugins: ['a'], n: 1 });
    await acct().sync({ twitter: entry('y') });
    expect(await open(hub.blob!)).toEqual({ v: 1, entries: { twitter: entry('y') }, plugins: ['a'], n: 2 });
  });

  it('carries a counter that goes up with each write, and an older blob is refused', async () => {
    const hub = standInHub(null);
    await acct().sync({ twitter: entry('x') });
    const before = hub.blob!;
    await acct().forget('twitter');
    expect(counterOf(await open(hub.blob!))).toBe(2);
    expect(Object.keys(await acct().entries())).toEqual([]);
    hub.blob = before; // the relay puts back the blob from before the Stop
    await expect(acct().entries()).rejects.toBeInstanceOf(BlobOlder);
    await expect(acct().sync({ twitter: entry('z') })).rejects.toBeInstanceOf(BlobOlder);
    expect(hub.writes).toBe(2);
  });

  it('a blob the app wrote without a counter still passes, and the next write counts on from what was seen', async () => {
    const hub = standInHub(null);
    await acct().sync({ twitter: entry('x') });
    hub.blob = await seal({ v: 1, entries: {}, plugins: ['a'] });
    expect(await acct().entries()).toEqual({});
    await acct().sync({ twitter: entry('y') });
    expect(counterOf(await open(hub.blob!))).toBe(2);
  });
});

describe('L5: the cookies synced', () => {
  const messenger = SERVICES.find((s) => s.id === 'messenger')!;
  const c = (name: string, value: string, domain: string) => ({ name, value, domain });

  it('Messenger: one site\'s sign-in whole, never one account\'s xs with another\'s c_user; only what the helper takes', async () => {
    standInChrome({
      '.messenger.com': [c('xs', 'xs-A', '.messenger.com'), c('c_user', 'A', '.messenger.com'), c('datr', 'dA', '.messenger.com')],
      '.facebook.com': [c('c_user', 'B', '.facebook.com'), c('fr', 'ad', '.facebook.com'), c('_fbp', 'tracker', '.facebook.com')],
    });
    expect(await readCookies(messenger)).toEqual({ xs: 'xs-A', c_user: 'A', datr: 'dA' });
  });

  it('Messenger: where both sites are signed in, facebook.com\'s as before, with the optional ones and no others', async () => {
    standInChrome({
      '.messenger.com': [c('xs', 'xs-A', '.messenger.com'), c('c_user', 'A', '.messenger.com'), c('datr', 'dA', '.messenger.com')],
      '.facebook.com': [c('xs', 'xs-B', '.facebook.com'), c('c_user', 'B', '.facebook.com'), c('datr', 'dB', '.facebook.com'), c('fr', 'f', '.facebook.com'), c('_fbp', 'tracker', '.facebook.com'), c('locale', 'en', '.facebook.com')],
    });
    expect(await readCookies(messenger)).toEqual({ xs: 'xs-B', c_user: 'B', datr: 'dB', fr: 'f' });
  });

  it('a cookie of a host under the site does not stand in for the site\'s own', async () => {
    standInChrome({ '.x.com': [c('auth_token', 'real', '.x.com'), c('auth_token', 'planted', 'sub.x.com'), c('ct0', 'c', '.x.com')] });
    expect((await readCookies(SERVICES.find((s) => s.id === 'twitter')!)).auth_token).toBe('real');
    standInChrome({ '.x.com': [c('auth_token', 'planted', 'sub.x.com'), c('auth_token', 'real', '.x.com'), c('ct0', 'c', '.x.com')] });
    expect((await readCookies(SERVICES.find((s) => s.id === 'twitter')!)).auth_token).toBe('real');
  });

  it('a service that names no optional cookies still syncs the whole site\'s (its helper is given them all)', async () => {
    standInChrome({ '.x.com': [c('auth_token', 'a', '.x.com'), c('ct0', 'c', '.x.com'), c('other', 'o', '.x.com')] });
    const whole = { ...SERVICES.find((s) => s.id === 'twitter')!, optional: undefined };
    expect(await readCookies(whole)).toEqual({ auth_token: 'a', ct0: 'c', other: 'o' });
  });

  it('Discord, X and Slack: only what each helper names, none of the site\'s other cookies', async () => {
    standInChrome({
      '.discord.com': [c('__dcfduid', 'x', '.discord.com'), c('locale', 'en', '.discord.com')],
      '.x.com': [c('auth_token', 'a', '.x.com'), c('ct0', 'c', '.x.com'), c('twid', 't', '.x.com'), c('guest_id', 'g', '.x.com'), c('_ga', 'tracker', '.x.com')],
      '.slack.com': [c('d', 'xoxd-1', '.slack.com'), c('d-s', '17', '.slack.com'), c('b', 'bb', '.slack.com'), c('_ga', 'tracker', '.slack.com'), c('OptanonConsent', 'o', '.slack.com')],
    });
    expect(await readCookies(SERVICES.find((s) => s.id === 'discord')!)).toEqual({});
    expect(await readCookies(SERVICES.find((s) => s.id === 'twitter')!)).toEqual({ auth_token: 'a', ct0: 'c', twid: 't' });
    expect(await readCookies(SERVICES.find((s) => s.id === 'slack')!)).toEqual({ d: 'xoxd-1', 'd-s': '17', b: 'bb' });
  });
});

describe('L9: the hub\'s number is 32 bytes', () => {
  it('a shorter or longer one is not signed', async () => {
    expect(() => helloBytes('00'.repeat(16), null)).toThrow();
    expect(() => helloBytes('00'.repeat(33), 'relay.test')).toThrow();
    expect(helloBytes('00'.repeat(32), null).length).toBe(13 + 32);
    standInHub(null, '00'.repeat(64));
    await expect(Hub.connect(new Uint8Array(32).fill(1), 'test', 'wss://relay.test/hub')).rejects.toThrow('The relay could not be signed in to.');
  });
});
