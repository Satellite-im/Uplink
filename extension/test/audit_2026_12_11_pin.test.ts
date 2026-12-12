// M3 of the audit of 2026-12-11: "Stay signed in" keeps the session on disk sealed under a PIN, asked once each time
// the browser starts (Matt, 2026-12-11: "PIN at browser start"). Argon2id is stood in for here (a real 64 MiB run
// takes most of a minute in Node), so this has a file of its own.
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { sha256 } from '@noble/hashes/sha2';

const runs: { m: number; t: number }[] = [];
vi.mock('@noble/hashes/argon2', () => ({
  argon2id: (password: Uint8Array, salt: Uint8Array, opts: { m: number; t: number }) => {
    runs.push({ m: opts.m, t: opts.t });
    return sha256(new Uint8Array([...password, ...salt]));
  },
}));

import { Keeper, PinTooShort } from '../src/ghost/keeper.ts';

const HUB = 'wss://relay.test/hub';
const SESSION = { v: 1 as const, hub: HUB, address: '0x9858EfFD232B4033E47d90003D41EC34EcaEda94', username: 'matt', identity: '11'.repeat(32), curlKey: '22'.repeat(32), stay: true };

let local: Map<string, unknown>;
let session: Map<string, unknown>;
beforeEach(() => {
  const area = (kept: Map<string, unknown>) => ({
    async get(key: string) {
      return kept.has(key) ? { [key]: structuredClone(kept.get(key)) } : {};
    },
    async set(items: Record<string, unknown>) {
      for (const [k, v] of Object.entries(items)) kept.set(k, structuredClone(v));
    },
    async remove(keys: string | string[]) {
      for (const k of Array.isArray(keys) ? keys : [keys]) kept.delete(k);
    },
  });
  local = new Map();
  session = new Map();
  (globalThis as unknown as { chrome: unknown }).chrome = { storage: { local: area(local), session: area(session) } };
  runs.length = 0;
});

/** The browser closed and opened again: what was in memory is gone. */
const restart = () => session.clear();

describe('staying signed in', () => {
  it('nothing of the keys is on disk in plain: only whose it is, and the sealed session', async () => {
    await Keeper.save(SESSION, 'a long pin 123');
    const disk = JSON.stringify([...local.entries()]);
    expect(disk).not.toContain(SESSION.identity);
    expect(disk).not.toContain(SESSION.curlKey);
    expect(disk).toContain('matt');
    expect([...local.keys()]).toEqual(['ghost-session-sealed']);
    expect(runs).toEqual([{ m: 64 * 1024, t: 3 }]);
  });

  it('after a restart it is locked until the PIN is given; a wrong one opens nothing', async () => {
    await Keeper.save(SESSION, 'a long pin 123');
    expect(await Keeper.load(HUB)).toEqual(SESSION);
    expect(await Keeper.locked()).toBeNull();
    restart();
    expect(await Keeper.load(HUB)).toBeNull();
    expect(await Keeper.locked()).toEqual({ address: SESSION.address, username: 'matt' });
    expect(await Keeper.unlock('a wrong pin 123', HUB)).toBeNull();
    expect(await Keeper.load(HUB)).toBeNull();
    expect(await Keeper.unlock('a long pin 123', HUB)).toEqual(SESSION);
    expect(await Keeper.load(HUB)).toEqual(SESSION);
    expect(await Keeper.locked()).toBeNull();
  });

  it('a PIN under six characters, or none, is refused and nothing is kept', async () => {
    await expect(Keeper.save(SESSION, '12345')).rejects.toBeInstanceOf(PinTooShort);
    await expect(Keeper.save(SESSION)).rejects.toBeInstanceOf(PinTooShort);
    expect([...local.keys()]).toEqual([]);
    expect([...session.keys()]).toEqual([]);
  });

  it('a kept copy that names cheaper settings is not opened with them', async () => {
    await Keeper.save(SESSION, 'a long pin 123');
    restart();
    local.set('ghost-session-sealed', { ...(local.get('ghost-session-sealed') as object), m: 8, t: 1 });
    runs.length = 0;
    expect(await Keeper.unlock('a long pin 123', HUB)).toBeNull();
    expect(runs).toEqual([]);
  });

  it('a kept copy belongs to its account: moved under another address it does not open', async () => {
    await Keeper.save(SESSION, 'a long pin 123');
    restart();
    local.set('ghost-session-sealed', { ...(local.get('ghost-session-sealed') as object), address: '0x0000000000000000000000000000000000000001' });
    expect(await Keeper.unlock('a long pin 123', HUB)).toBeNull();
  });

  it('opened on a build with another hub, it is this build\'s', async () => {
    await Keeper.save(SESSION, 'a long pin 123');
    restart();
    expect((await Keeper.unlock('a long pin 123', 'wss://new-hub.test/hub'))?.hub).toBe('wss://new-hub.test/hub');
  });
});

describe('not staying, and what came before', () => {
  it('without "Stay signed in" nothing touches the disk, and a restart is signed out', async () => {
    await Keeper.save({ ...SESSION, stay: false });
    expect([...local.keys()]).toEqual([]);
    expect(await Keeper.load(HUB)).toEqual({ ...SESSION, stay: false });
    restart();
    expect(await Keeper.load(HUB)).toBeNull();
    expect(await Keeper.locked()).toBeNull();
  });

  it('signing in without it after having stayed removes the sealed copy', async () => {
    await Keeper.save(SESSION, 'a long pin 123');
    await Keeper.save({ ...SESSION, stay: false });
    expect([...local.keys()]).toEqual([]);
  });

  it('a session 0.2.3 kept on disk in plain is taken off the disk and held for this run only', async () => {
    local.set('ghost-session', SESSION);
    expect(await Keeper.load(HUB)).toEqual({ ...SESSION, stay: false });
    expect([...local.keys()]).toEqual([]);
    restart();
    expect(await Keeper.load(HUB)).toBeNull();
  });

  it('sign out leaves nothing in either place', async () => {
    await Keeper.save(SESSION, 'a long pin 123');
    await Keeper.clear();
    expect([...local.keys()]).toEqual([]);
    expect([...session.keys()]).toEqual([]);
  });
});
