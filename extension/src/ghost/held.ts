// What the extension keeps of the services between one event and the next, and where (the Stage 1 security baseline,
// 2026-12-01: "reusable Discord/Slack tokens and cookie-derived material are held in chrome.storage.local; cleanup paths
// do not clearly remove all service tokens").
//
// - Discord's and Slack's tokens, seen in their own requests (background.ts): in chrome.storage.session only, which the
//   browser holds in memory and empties when it closes; kept only while an Uplink account is signed in here, and let go
//   of by Sign out and by that service's Forget.
// - What was last synced of each service: a SHA-256 of its cookies, never the cookies, so an unchanged sign-in isn't
//   sealed and sent again.
// - The services the person stopped syncing (Forget): their ids alone. Nothing syncs them again on its own; a press of
//   Sync (or Capture & sync all) does.
//
// Up to 0.2.2 the tokens and every synced cookie's value (`tokens`, `synced-prints`) lay in chrome.storage.local, on
// disk, for good: [dropOld] removes them as the worker starts.
import { sha256 } from '@noble/hashes/sha2';
import { hex, utf8 } from './crypto.ts';

const TOKENS = 'tokens';
const SYNCED = 'synced-hashes';
const STOPPED = 'stopped';
const OLD = ['tokens', 'synced-prints'];

async function read<T>(area: chrome.storage.StorageArea, key: string, none: T): Promise<T> {
  try {
    return ((await area.get(key))[key] as T | undefined) ?? none;
  } catch {
    return none;
  }
}

/** What versions up to 0.2.2 kept on disk: the tokens, and the synced cookies themselves. */
export async function dropOld(): Promise<void> {
  await chrome.storage.local.remove(OLD);
}

// --- tokens ---------------------------------------------------------------------------------------------------------

/** The tokens seen in the services' own requests, by service id. */
export function heldTokens(): Promise<Record<string, string>> {
  return read(chrome.storage.session, TOKENS, {} as Record<string, string>);
}

/** Keeps [token] as [id]'s, in memory; whether it is new (a new one replaces the old). */
export async function keepToken(id: string, token: string): Promise<boolean> {
  const held = await heldTokens();
  if (held[id] === token) return false;
  await chrome.storage.session.set({ [TOKENS]: { ...held, [id]: token } });
  return true;
}

/** Lets go of [id]'s token, or of every one. */
export async function dropTokens(id?: string): Promise<void> {
  if (id === undefined) return chrome.storage.session.remove(TOKENS);
  const held = await heldTokens();
  if (!(id in held)) return;
  delete held[id];
  await chrome.storage.session.set({ [TOKENS]: held });
}

// --- what was synced ------------------------------------------------------------------------------------------------

/** A service's cookies as one SHA-256, in hex: the same cookies give the same, and nothing of them can be read back. */
export function fingerprint(cookies: Record<string, string>): string {
  return hex(sha256(utf8(Object.keys(cookies).sort().map((k) => `${k}=${cookies[k]}`).join(';'))));
}

/** The fingerprint last synced of each service, by id. */
export function syncedPrints(): Promise<Record<string, string>> {
  return read(chrome.storage.local, SYNCED, {} as Record<string, string>);
}

/** Notes [entries] as synced. */
export async function rememberSynced(entries: Record<string, { cookies: Record<string, string> }>): Promise<void> {
  const prints: Record<string, string> = {};
  for (const [id, e] of Object.entries(entries)) prints[id] = fingerprint(e.cookies);
  await chrome.storage.local.set({ [SYNCED]: { ...(await syncedPrints()), ...prints } });
}

/** Forgets that [id] was synced. */
export async function forgetSynced(id: string): Promise<void> {
  const prints = await syncedPrints();
  delete prints[id];
  await chrome.storage.local.set({ [SYNCED]: prints });
}

// --- stopped --------------------------------------------------------------------------------------------------------

/** The services the person stopped syncing. */
export async function stopped(): Promise<Set<string>> {
  return new Set(await read(chrome.storage.local, STOPPED, [] as string[]));
}

/** [id] stopped: never synced again on its own. */
export async function stop(id: string): Promise<void> {
  const ids = await stopped();
  ids.add(id);
  await chrome.storage.local.set({ [STOPPED]: [...ids] });
}

/** [ids] synced again, as the person asked. */
export async function resume(ids: string[]): Promise<void> {
  const had = await stopped();
  if (!ids.some((id) => had.has(id))) return;
  for (const id of ids) had.delete(id);
  await chrome.storage.local.set({ [STOPPED]: [...had] });
}

/** Signed out: everything above let go of. */
export async function dropAll(): Promise<void> {
  await chrome.storage.session.remove(TOKENS);
  // With them the note of the newest blob seen for the account (account.ts): it names the account's address.
  await chrome.storage.local.remove([SYNCED, STOPPED, 'blob-seen', ...OLD]);
}
