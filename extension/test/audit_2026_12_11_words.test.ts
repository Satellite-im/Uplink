// L1 of the audit of 2026-12-11: a password's backup that holds no words is not signed in with. Argon2id is stood in
// for here (a real run at the settings the extension now insists on takes most of a minute in Node), which is why
// this test has a file of its own.
import { afterEach, expect, it, vi } from 'vitest';
import { sha256 } from '@noble/hashes/sha2';

vi.mock('@noble/hashes/argon2', () => ({
  argon2id: (password: Uint8Array, salt: Uint8Array) => sha256(new Uint8Array([...password, ...salt])),
}));

import { GhostAccount } from '../src/ghost/account.ts';
import { ARGON_MEMORY_KIB, ARGON_PASSES, b64, gcmSeal, passwordKey, utf8 } from '../src/ghost/crypto.ts';

const ADDRESS = '0x9858EfFD232B4033E47d90003D41EC34EcaEda94';
const WORDS = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
const real = globalThis.WebSocket;
afterEach(() => {
  globalThis.WebSocket = real;
});

async function signIn(inner: Record<string, unknown>): Promise<GhostAccount> {
  const salt = new Uint8Array(16).fill(9);
  const pwKey = passwordKey('pw', salt, ARGON_MEMORY_KIB, ARGON_PASSES, 1);
  const gz = new Uint8Array(await new Response(new Blob([utf8(JSON.stringify(inner)) as BlobPart]).stream().pipeThrough(new CompressionStream('gzip'))).arrayBuffer());
  const blob = JSON.stringify({ v: 1, k: 'argon2id', c: b64(await gcmSeal(pwKey, gz, utf8(`ghost-account v1|${ADDRESS.toLowerCase()}|password`))) });
  const answers: Record<string, Record<string, unknown>> = {
    'acct-find': { kdf: { m: ARGON_MEMORY_KIB, t: ARGON_PASSES, p: 1, s: b64(salt) } },
    'acct-get': { blob, a: ADDRESS },
  };
  class StandIn {
    binaryType = 'blob';
    onmessage?: (e: { data: unknown }) => void;
    onclose?: () => void;
    constructor(readonly url: string) {
      queueMicrotask(() => this.onmessage?.({ data: JSON.stringify({ hello: '00'.repeat(32), v2: true }) }));
    }
    send(data: string) {
      const m = JSON.parse(data) as { dir?: string };
      queueMicrotask(() => this.onmessage?.({ data: JSON.stringify(m.dir ? { dir: m.dir, ...answers[m.dir] } : { ok: true }) }));
    }
    close() {}
  }
  globalThis.WebSocket = StandIn as unknown as typeof WebSocket;
  return GhostAccount.signInWithPassword('victim', 'pw', {}, 'wss://relay.test/hub');
}

it('a backup with its twelve words signs in', async () => {
  const acct = await signIn({ v: 1, w: WORDS, i: '11'.repeat(32), u: 'victim' });
  expect(acct.username).toBe('victim');
});

it('a backup with no words, or too few, is refused, where it gave the seal key of the empty phrase', async () => {
  await expect(signIn({ v: 1, i: '11'.repeat(32), u: 'victim' })).rejects.toThrow('That account could not be read.');
  await expect(signIn({ v: 1, w: '', i: '11'.repeat(32), u: 'victim' })).rejects.toThrow('That account could not be read.');
  await expect(signIn({ v: 1, w: 'abandon about', i: '11'.repeat(32), u: 'victim' })).rejects.toThrow('That account could not be read.');
});

it('a backup whose words are another account\'s is refused, as the app refuses it', async () => {
  const others = 'legal winner thank year wave sausage worth useful legal winner thank yellow';
  await expect(signIn({ v: 1, w: others, i: '11'.repeat(32), u: 'victim' })).rejects.toThrow('That account could not be read.');
});
