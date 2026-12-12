// What the audit of 2026-12-11 changed, each held here (audits/uplink-keys-extension/2026-12-11/AUDIT.md).
import { afterEach, describe, expect, it } from 'vitest';
import { GhostAccount } from '../src/ghost/account.ts';
import { ARGON_MEMORY_KIB, ARGON_PASSES, b64, kdfUsable, unb64, unhex, utf8 } from '../src/ghost/crypto.ts';
import { Hub } from '../src/ghost/relay.ts';
import { GOOGLE, SERVICES } from '../src/ghost/services.ts';
import { fromService, hostOfService, ownPage, tokenIn } from '../src/ghost/tokens.ts';

const NONCE = '00'.repeat(32);
const SALT = b64(new Uint8Array(16).fill(7));

/** A stand-in for the browser's WebSocket: the hub's sign-in, then an answer to each `dir` asked. */
function standInHub(answers: Record<string, (m: Record<string, unknown>) => Record<string, unknown>>, hello: unknown = NONCE) {
  const asked: Record<string, unknown>[] = [];
  class StandIn {
    binaryType = 'blob';
    onmessage?: (e: { data: unknown }) => void;
    onerror?: () => void;
    onclose?: () => void;
    constructor(readonly url: string) {
      queueMicrotask(() => this.onmessage?.({ data: JSON.stringify({ hello, v2: true }) }));
    }
    send(data: string) {
      const m = JSON.parse(data) as Record<string, unknown>;
      if (typeof m.dir !== 'string') return queueMicrotask(() => this.onmessage?.({ data: JSON.stringify({ ok: true }) }));
      asked.push(m);
      queueMicrotask(() => this.onmessage?.({ data: JSON.stringify({ dir: m.dir, ...(answers[m.dir as string]?.(m) ?? {}) }) }));
    }
    close() {
      queueMicrotask(() => this.onclose?.());
    }
  }
  globalThis.WebSocket = StandIn as unknown as typeof WebSocket;
  return asked;
}

const real = globalThis.WebSocket;
afterEach(() => {
  globalThis.WebSocket = real;
});

describe('M1: Argon2 settings under the app\'s own are refused', () => {
  it('the app\'s settings pass; less memory, fewer passes, odd numbers and a short salt do not', () => {
    expect(kdfUsable({ m: ARGON_MEMORY_KIB, t: ARGON_PASSES, p: 1, s: SALT })).toBe(true);
    expect(kdfUsable({ m: 131072, t: 4, p: 2, s: SALT })).toBe(true);
    for (const bad of [
      { m: 8, t: 1, p: 1, s: SALT },
      { m: ARGON_MEMORY_KIB - 1, t: ARGON_PASSES, p: 1, s: SALT },
      { m: ARGON_MEMORY_KIB, t: ARGON_PASSES - 1, p: 1, s: SALT },
      { m: ARGON_MEMORY_KIB, t: ARGON_PASSES, p: 0, s: SALT },
      { m: 2 ** 31, t: ARGON_PASSES, p: 1, s: SALT },
      { m: ARGON_MEMORY_KIB, t: 1e6, p: 1, s: SALT },
      { m: ARGON_MEMORY_KIB + 0.5, t: ARGON_PASSES, p: 1, s: SALT },
      { m: ARGON_MEMORY_KIB, t: ARGON_PASSES, p: 1, s: b64(new Uint8Array(4)) },
      { m: ARGON_MEMORY_KIB, t: ARGON_PASSES, p: 1, s: '***' },
      { m: '65536', t: 3, p: 1, s: SALT },
      null,
      undefined,
    ]) {
      expect(kdfUsable(bad), JSON.stringify(bad)).toBe(false);
    }
  });

  it('a relay that names weak settings is sent no proof of the password', async () => {
    const asked = standInHub({ 'acct-find': () => ({ kdf: { m: 8, t: 1, p: 1, s: SALT } }), 'acct-get': () => ({ none: true }) });
    await expect(GhostAccount.signInWithPassword('victim', 'correct horse battery', {}, 'wss://relay.test/hub')).rejects.toThrow('That account could not be read.');
    expect(asked.map((m) => m.dir)).toEqual(['acct-find']);
  });
});

describe('L2: a token counts only from the service\'s own pages', () => {
  const slack = SERVICES.find((s) => s.id === 'slack')!;
  const discord = SERVICES.find((s) => s.id === 'discord')!;
  const header = [{ name: 'Authorization', value: 'p'.repeat(40) }];

  it('Slack: from app.slack.com yes (Chrome\'s initiator, Firefox\'s originUrl); from elsewhere, or nowhere, no', () => {
    const url = 'https://team.slack.com/api/client.boot?token=xoxc-1';
    expect(tokenIn(slack, { url, initiator: 'https://app.slack.com' })).toBe('xoxc-1');
    expect(tokenIn(slack, { url, originUrl: 'https://app.slack.com/client/T1' })).toBe('xoxc-1');
    expect(tokenIn(slack, { url: 'https://team.slack.com/api/x', initiator: 'https://app.slack.com', requestBody: { formData: { token: ['xoxc-2'] } } })).toBe('xoxc-2');
    expect(tokenIn(slack, { url, initiator: 'https://evil.example' })).toBeUndefined();
    expect(tokenIn(slack, { url, initiator: 'https://notslack.com' })).toBeUndefined();
    expect(tokenIn(slack, { url, initiator: 'https://slack.com.evil.example' })).toBeUndefined();
    expect(tokenIn(slack, { url, initiator: 'http://app.slack.com' })).toBeUndefined();
    expect(tokenIn(slack, { url, initiator: 'https://www.facebook.com' })).toBeUndefined();
    expect(tokenIn(slack, { url, initiator: 'null' })).toBeUndefined();
    expect(tokenIn(slack, { url })).toBeUndefined();
    expect(tokenIn(slack, { url: 'https://team.slack.com/api/x?token=xoxb-bot', initiator: 'https://app.slack.com' })).toBeUndefined();
  });

  it('Discord: the person\'s own token from discord.com; an app\'s, or one from elsewhere, no', () => {
    const url = 'https://discord.com/api/v9/users/@me';
    expect(tokenIn(discord, { url, initiator: 'https://discord.com', requestHeaders: header })).toBe('p'.repeat(40));
    expect(tokenIn(discord, { url, initiator: 'https://canary.discord.com', requestHeaders: header })).toBe('p'.repeat(40));
    expect(tokenIn(discord, { url, initiator: 'https://evil.example', requestHeaders: header })).toBeUndefined();
    expect(tokenIn(discord, { url, initiator: 'https://discord.com', requestHeaders: [{ name: 'authorization', value: `Bearer ${'p'.repeat(40)}` }] })).toBeUndefined();
    expect(tokenIn(SERVICES.find((s) => s.id === 'twitter')!, { url, initiator: 'https://x.com', requestHeaders: header })).toBeUndefined();
  });

  it('a host is the service\'s by its whole name, not by how it ends', () => {
    expect(hostOfService(GOOGLE, 'google.com')).toBe(true);
    expect(hostOfService(GOOGLE, 'accounts.google.com')).toBe(true);
    expect(hostOfService(GOOGLE, 'notgoogle.com')).toBe(false);
    expect(fromService(GOOGLE, { url: '', initiator: 'https://notgoogle.com' })).toBe(false);
  });
});

describe('L7: unhex reads hex and nothing else', () => {
  it('reads both cases; throws on a sign, a space, a letter past f, or an odd length', () => {
    expect([...unhex('00ffAb')]).toEqual([0, 255, 171]);
    expect([...unhex('')]).toEqual([]);
    for (const bad of ['-f', '+f', ' f', 'zz', '1x', 'abc', '0x00']) expect(() => unhex(bad), bad).toThrow('not hex');
  });

  it('a hub whose number is not hex fails the connection, where its bad digits were signed as zeros', async () => {
    standInHub({}, 'zz'.repeat(32));
    await expect(Hub.connect(new Uint8Array(32).fill(1), 'test', 'wss://relay.test/hub')).rejects.toThrow('The relay could not be signed in to.');
  });
});

describe('smaller notes', () => {
  it('I1: only the extension\'s own pages are answered', () => {
    const root = 'chrome-extension://abc/';
    expect(ownPage({ id: 'abc', url: `${root}popup.html` }, 'abc', root)).toBe(true);
    expect(ownPage({ id: 'abc' }, 'abc', root)).toBe(true);
    expect(ownPage({ id: 'other', url: 'chrome-extension://other/x.html' }, 'abc', root)).toBe(false);
    expect(ownPage({ id: 'abc', url: 'https://www.facebook.com/' }, 'abc', root)).toBe(false);
    expect(ownPage({}, 'abc', root)).toBe(false);
  });

  it('I2: b64 takes a large blob, and gives what it gave', () => {
    const big = Uint8Array.from({ length: 300_000 }, (_, i) => i & 0xff);
    expect(Buffer.from(unb64(b64(big))).equals(Buffer.from(big))).toBe(true);
    expect(b64(big)).toBe(Buffer.from(big).toString('base64'));
    expect(b64(utf8('hello'))).toBe('aGVsbG8=');
  });
});
