// Where the extension keeps a signed-in Uplink account between one click and the next. Two ways, the person's choice
// ("Stay signed in"):
//
// - Off (the default): chrome.storage.session — the browser holds it in memory and empties it when it closes. The
//   account's identity key and the cURL-seal key are there only while the browser is open, and never on disk.
// - On: kept across restarts in chrome.storage.local, on disk, **sealed under a PIN** the person chooses (Argon2id,
//   the account's own settings, then AES-256-GCM). The browser asks for the PIN once each time it starts; opened, the
//   session is held in chrome.storage.session like the other way. A copy of the browser's profile is then not the
//   account: the PIN has to be guessed too, at one Argon2id run a guess (audit of 2026-12-11, M3; Matt: "PIN at
//   browser start"). A short PIN can still be guessed by someone with the copy and patience: six digits is a million
//   runs. Up to 0.2.3 this copy lay there in plain; [Keeper.load] takes such a one off the disk as it meets it.
//
// What is kept is the account id (the EIP-55 address), the username, the P-256 identity private key (hex) the hub
// knows the account's devices by, and the seed-derived key the synced cURL entries are sealed with (hex). Never the
// recovery words or the password — those are used the moment they are typed and discarded.
import { ARGON_MEMORY_KIB, ARGON_PASSES, b64, gcmOpen, gcmSeal, passwordKey, randomBytes, unb64, utf8 } from './crypto.ts';
import { HUB_URL } from './relay.ts';

export interface Session {
  v: 1;
  /** The hub this session is with: always this build's own. One kept by a build that named another hub is moved
   *  over as it is loaded ([Keeper.load]); the identity is the account's at every relay. */
  hub: string;
  address: string;
  username: string;
  /** The P-256 identity private key, 32 bytes as hex. */
  identity: string;
  /** The cURL-entry seal key, 32 bytes as hex. */
  curlKey: string;
  stay: boolean;
}

/** What "Stay signed in" keeps on disk: whose it is, in the clear, and the session sealed under the PIN. */
interface Sealed {
  v: 1;
  address: string;
  username: string;
  /** Argon2id's salt (base64) and settings for the PIN. */
  s: string;
  m: number;
  t: number;
  /** The session, AES-256-GCM under the PIN's key. */
  c: string;
}

const KEY = 'ghost-session';
const SEALED = 'ghost-session-sealed';

/** The fewest characters a PIN may have. */
export const PIN_MIN = 6;

/** The PIN is too short to keep a session under. */
export class PinTooShort extends Error {
  constructor() {
    super(`Choose a PIN of ${PIN_MIN} characters or more to stay signed in. Longer is safer; letters count.`);
  }
}

const aadOf = (address: string): Uint8Array => utf8(`uplink-keys pin v1|${address.toLowerCase()}`);

export const Keeper = {
  /** The open session, or null: signed out, or kept under a PIN not yet given ([locked]). */
  async load(hub: string = HUB_URL): Promise<Session | null> {
    const open = (await chrome.storage.session.get(KEY))[KEY] as Session | undefined;
    if (open && open.v === 1) {
      if (open.hub === hub) return open;
      // Kept by a build that dialled another hub (an update moved it): from now on this build's, and kept so.
      const moved = { ...open, hub };
      await chrome.storage.session.set({ [KEY]: moved });
      return moved;
    }
    // What a version up to 0.2.3 kept on disk in plain: taken off the disk and held in memory for this run of the
    // browser. The next start asks for a sign-in, and a PIN if it is to stay.
    const plain = (await chrome.storage.local.get(KEY))[KEY] as Session | undefined;
    if (plain && plain.v === 1) {
      const moved = { ...plain, hub, stay: false };
      await chrome.storage.session.set({ [KEY]: moved });
      await chrome.storage.local.remove(KEY);
      return moved;
    }
    return null;
  },

  /** Whose session waits under a PIN, where one does and it is not open; else null. */
  async locked(): Promise<{ address: string; username: string } | null> {
    const open = (await chrome.storage.session.get(KEY))[KEY] as Session | undefined;
    if (open && open.v === 1) return null;
    const sealed = (await chrome.storage.local.get(SEALED))[SEALED] as Sealed | undefined;
    return sealed && sealed.v === 1 ? { address: sealed.address, username: sealed.username } : null;
  },

  /** Opens the kept session with [pin] and holds it for this run of the browser. null where the PIN is not it. */
  async unlock(pin: string, hub: string = HUB_URL): Promise<Session | null> {
    const sealed = (await chrome.storage.local.get(SEALED))[SEALED] as Sealed | undefined;
    if (!sealed || sealed.v !== 1) return null;
    // Only this build's own settings are taken: what is on disk is not trusted to name cheaper ones.
    if (sealed.m !== ARGON_MEMORY_KIB || sealed.t !== ARGON_PASSES) return null;
    let clear: Uint8Array | null = null;
    try {
      clear = await gcmOpen(passwordKey(pin, unb64(sealed.s), sealed.m, sealed.t, 1), unb64(sealed.c), aadOf(sealed.address));
    } catch {
      clear = null;
    }
    if (!clear) return null;
    const session = { ...(JSON.parse(new TextDecoder().decode(clear)) as Session), hub, stay: true };
    await chrome.storage.session.set({ [KEY]: session });
    return session;
  },

  /** Keeps [session]: in memory, and, where it is to stay, on disk under [pin] as well. */
  async save(session: Session, pin?: string): Promise<void> {
    if (session.stay) {
      if (!pin || pin.length < PIN_MIN) throw new PinTooShort();
      const salt = randomBytes(16);
      const key = passwordKey(pin, salt, ARGON_MEMORY_KIB, ARGON_PASSES, 1);
      const c = await gcmSeal(key, utf8(JSON.stringify(session)), aadOf(session.address));
      const sealed: Sealed = { v: 1, address: session.address, username: session.username, s: b64(salt), m: ARGON_MEMORY_KIB, t: ARGON_PASSES, c: b64(c) };
      await chrome.storage.local.set({ [SEALED]: sealed });
    } else {
      await chrome.storage.local.remove(SEALED);
    }
    await chrome.storage.local.remove(KEY);
    await chrome.storage.session.set({ [KEY]: session });
  },

  async clear(): Promise<void> {
    await chrome.storage.session.remove(KEY);
    await chrome.storage.local.remove([KEY, SEALED]);
  },
};
