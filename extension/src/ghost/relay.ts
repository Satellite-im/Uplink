// The connection to the Uplink relay's hub (messaging/relay/lib/hub.dart), as a device of the account: the
// same handshake the app makes (sign the hub's nonce with the P-256 identity), then the request/reply `dir` messages
// the app uses. We use only `acct-find` / `acct-get` / `acct-seed` to sign in and `curl-keep` / `curl-kept` to carry
// the captured cookies. The relay holds the cookies only sealed; it cannot read them.
import { b64, identityPublicOf, idOf, signIdentity, unhex, utf8, type Bytes } from './crypto.ts';

const GREETING = 'ghost-hub v1 '; // hub.dart's `greeting`
// hub.dart's `greetingV2`: a sign-in bound to the host dialled, signed wherever the hub's hello offers it. A v1
// signature says nothing of where it was made, and a relay that has seen the account sign in with v2 takes no v1 from
// it again, so an extension signing v1 would be refused for good once any app of the account signs v2.
const GREETING_V2 = 'ghost-hub v2 ';
const DEFAULT_HUB = 'wss://satellite.im/hub';

/** The host a v2 sign-in names for `url`: lower case, with its port only where it is not the scheme's own (the app's
 * `HubCarrier.hostOf`). */
export function hostOf(url: string): string {
  const u = new URL(url);
  return u.port ? `${u.hostname}:${u.port}` : u.hostname;
}

/** What is signed for the hub's number `nonceHex`: v2, bound to `v2Host`, where the hub offers it; else v1. */
export function helloBytes(nonceHex: string, v2Host: string | null): Uint8Array {
  const nonce = unhex(nonceHex);
  // The hub's number is 32 bytes (hub.dart). Anything else is not a sign-in to be signed for.
  if (nonce.length !== 32) throw new Error('not a hub number');
  if (v2Host == null) return new Uint8Array([...utf8(GREETING), ...nonce]);
  const host = utf8(v2Host).slice(0, 255);
  return new Uint8Array([...utf8(GREETING_V2), host.length, ...host, ...nonce]);
}

// Replaced at build time by esbuild's `define` (see build.mjs); the live hub otherwise.
declare const __GHOST_HUB__: string | undefined;

/** The hub endpoint, fixed at build time; falls back to the live one. */
export const HUB_URL: string = (typeof __GHOST_HUB__ !== 'undefined' && __GHOST_HUB__) || DEFAULT_HUB;

export class RelayError extends Error {}

interface Pending {
  dir: string;
  resolve: (m: Record<string, unknown>) => void;
  reject: (e: Error) => void;
  timer: ReturnType<typeof setTimeout>;
}

/** A live hub connection under one identity. `connect` resolves once the hub has accepted the handshake. */
export class Hub {
  private ws: WebSocket;
  private readonly pending: Pending[] = [];
  private ready = false;
  private closedWith: Error | null = null;

  private constructor(
    private readonly url: string,
    private readonly scalar: Bytes,
    readonly id: string,
    private readonly device: string,
    private readonly onReady: () => void,
    private readonly onError: (e: Error) => void,
  ) {
    this.ws = new WebSocket(url);
    this.ws.binaryType = 'arraybuffer';
    this.ws.onmessage = (e) => this.heard(e.data);
    this.ws.onerror = () => this.fail(new RelayError('The relay could not be reached.'));
    this.ws.onclose = () => this.fail(this.closedWith ?? new RelayError('The relay connection closed.'));
  }

  /** Opens a hub connection as `scalar` (a P-256 identity private key). `device` is shown on the account's device list. */
  static connect(scalar: Bytes, device: string, url: string = HUB_URL): Promise<Hub> {
    return new Promise((resolve, reject) => {
      const id = idOf(identityPublicOf(scalar));
      const hub = new Hub(url, scalar, id, device, () => resolve(hub), reject);
    });
  }

  private fail(e: Error): void {
    if (this.closedWith) return;
    this.closedWith = e;
    for (const p of this.pending.splice(0)) {
      clearTimeout(p.timer);
      p.reject(e);
    }
    if (!this.ready) this.onError(e);
  }

  private heard(data: unknown): void {
    if (typeof data !== 'string') return; // binary packets (presence etc.) are not used here
    let m: Record<string, unknown>;
    try {
      m = JSON.parse(data);
    } catch {
      return;
    }
    if (!this.ready) {
      if (typeof m.hello === 'string') {
        try {
          // A hub reached over TLS that does not take the sign-in bound to its host (v2) is not signed in to: the
          // old one (v1) says nothing of where it was made, so a relay could pass it on (audit of 2026-12-11, L9;
          // Uplink's relays all take v2 since 2026-12-11). A developer's own relay on this computer is still taken.
          if (m.v2 !== true && !this.url.startsWith('ws://')) {
            this.fail(new RelayError('This relay does not take the newer sign-in. Update the relay, then try again.'));
            this.close();
            return;
          }
          this.sayHello(m.hello, m.v2 === true);
        } catch {
          this.fail(new RelayError('The relay could not be signed in to.'));
          this.close();
        }
        return;
      }
      if (m.ok === true) {
        this.ready = true;
        this.onReady();
        return;
      }
      if (m.ok === false) {
        this.closedWith = new RelayError(`${m.err ?? 'The relay refused the connection.'}`);
        return;
      }
      return;
    }
    const dir = m.dir;
    if (typeof dir !== 'string') return;
    if (dir === 'err') {
      const about = m.about;
      const i = this.pending.findIndex((p) => p.dir === about);
      if (i >= 0) {
        const [p] = this.pending.splice(i, 1);
        clearTimeout(p.timer);
        p.reject(new RelayError(`${m.err ?? 'The relay could not do that.'}`));
      }
      return;
    }
    const i = this.pending.findIndex((p) => p.dir === dir);
    if (i >= 0) {
      const [p] = this.pending.splice(i, 1);
      clearTimeout(p.timer);
      p.resolve(m);
    }
  }

  private sayHello(nonceHex: string, v2: boolean): void {
    const host = v2 ? hostOf(this.url) : null;
    const sig = signIdentity(this.scalar, helloBytes(nonceHex, host));
    this.ws.send(JSON.stringify({ id: this.id, key: b64(identityPublicOf(this.scalar)), sig: b64(sig), ...(host != null ? { v: 2, host } : {}), device: this.device }));
  }

  /** Sends `{dir, ...body}` and resolves on the reply whose `dir` matches (or rejects on an `err` about it). */
  ask(dir: string, body: Record<string, unknown> = {}, waitMs = 25000): Promise<Record<string, unknown>> {
    if (this.closedWith) return Promise.reject(this.closedWith);
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        const i = this.pending.findIndex((p) => p.resolve === resolve);
        if (i >= 0) this.pending.splice(i, 1);
        reject(new RelayError('The relay did not answer in time.'));
      }, waitMs);
      this.pending.push({ dir, resolve, reject, timer });
      this.ws.send(JSON.stringify({ dir, ...body }));
    });
  }

  close(): void {
    this.closedWith ??= new RelayError('closed');
    try {
      this.ws.close(1000, 'done');
    } catch {
      // already closing
    }
  }
}
