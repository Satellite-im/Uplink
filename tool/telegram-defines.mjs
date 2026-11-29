// The Telegram app id and hash a release is built with (lib/inbox/telegram.dart), as `--dart-define`s, read from
// ~/.config/ghostmessaging/telegram.env (two lines, made once from my.telegram.org › API development tools):
//
//   TELEGRAM_API_ID=1234567
//   TELEGRAM_API_HASH=0123456789abcdef0123456789abcdef
//
// They are Matt's, registered to his number, and never in the repository (the source is published). Without the
// file a release still builds, with Telegram shown as not in this build. Values are never printed.
import { existsSync, readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

export const telegramEnv = join(homedir(), '.config/ghostmessaging/telegram.env');

// KLIPY's app key (lib/plugins/embeds.dart: a link to one of KLIPY's GIF pages is asked of KLIPY's API by it), from
// ~/.config/ghostmessaging/klipy.env, one line `KLIPY_APP_KEY=…`, made once at partner.klipy.com › API Keys. Matt's,
// never in the repository; without the file a release builds and those links have no preview. Never printed.
export const klipyEnv = join(homedir(), '.config/ghostmessaging/klipy.env');
function klipyDefine() {
  if (!existsSync(klipyEnv)) return [];
  const m = readFileSync(klipyEnv, 'utf8').match(/^\s*KLIPY_APP_KEY\s*=\s*([A-Za-z0-9_-]{8,200})\s*$/m);
  if (!m) throw new Error(`${klipyEnv} needs one line: KLIPY_APP_KEY=<the key>.`);
  return [`--dart-define=KLIPY_APP_KEY=${m[1]}`];
}

// The app's WalletConnect project id (lib/wallet/wallet.dart: the Wallet plugin connects a person's own wallet over
// WalletConnect's relay, which takes no connection without one), from ~/.config/ghostmessaging/walletconnect.env, one
// line `WALLETCONNECT_PROJECT_ID=…`: 32 hex digits, made once at dashboard.reown.com. It is public where it is used
// (every site that uses WalletConnect ships its own in its pages), but it is Matt's project and is kept out of the
// repository as the others are. Without the file a release builds and the Wallet plugin says it can't connect a wallet.
export const walletEnv = join(homedir(), '.config/ghostmessaging/walletconnect.env');
function walletDefine() {
  if (!existsSync(walletEnv)) return [];
  const m = readFileSync(walletEnv, 'utf8').match(/^\s*WALLETCONNECT_PROJECT_ID\s*=\s*([0-9a-f]{32})\s*$/m);
  if (!m) throw new Error(`${walletEnv} needs one line: WALLETCONNECT_PROJECT_ID=<32 hex digits>.`);
  return [`--dart-define=WALLETCONNECT_PROJECT_ID=${m[1]}`];
}

// The PostHog project key usage events go to (lib/analytics/analytics.dart; Matt, 2026-11-29), from
// ~/.config/ghostmessaging/posthog.env, one line `POSTHOG_KEY=phc_…`, from PostHog › Project settings. A project key
// only sends events and is public in every app that uses it, but it is kept out of the repository as the others are.
// Without the file a release builds with no usage events at all and no Settings › Share usage. Never printed.
export const posthogEnv = join(homedir(), '.config/ghostmessaging/posthog.env');
export function posthogDefine() {
  if (!existsSync(posthogEnv)) return [];
  const m = readFileSync(posthogEnv, 'utf8').match(/^\s*POSTHOG_KEY\s*=\s*(phc_[A-Za-z0-9]{20,100})\s*$/m);
  if (!m) throw new Error(`${posthogEnv} needs one line: POSTHOG_KEY=phc_<the project key>.`);
  return [`--dart-define=POSTHOG_KEY=${m[1]}`];
}

/** The `--dart-define`s, and a line saying which (without the values). */
export function telegramDefines() {
  const posthog = posthogDefine();
  const wallet = [...walletDefine(), ...posthog];
  const klipy = [...klipyDefine(), ...wallet];
  const andKlipy = `${klipy.length > wallet.length ? '; KLIPY previews on' : '; no KLIPY key'}${wallet.length > posthog.length ? '; wallets connect' : '; no WalletConnect project id'}${posthog.length ? '; usage events on' : '; no PostHog key'}`;
  if (!existsSync(telegramEnv)) return { args: klipy, said: `  (no ${telegramEnv}: Telegram is off in this build${andKlipy})` };
  const kept = {};
  for (const line of readFileSync(telegramEnv, 'utf8').split('\n')) {
    const m = line.match(/^\s*(TELEGRAM_API_ID|TELEGRAM_API_HASH)\s*=\s*(\S+)\s*$/);
    if (m) kept[m[1]] = m[2];
  }
  if (!/^[0-9]{3,12}$/.test(kept.TELEGRAM_API_ID ?? '') || !/^[0-9a-f]{32}$/.test(kept.TELEGRAM_API_HASH ?? '')) {
    throw new Error(`${telegramEnv} needs TELEGRAM_API_ID (digits) and TELEGRAM_API_HASH (32 hex characters), one a line.`);
  }
  return {
    args: [`--dart-define=TELEGRAM_API_ID=${kept.TELEGRAM_API_ID}`, `--dart-define=TELEGRAM_API_HASH=${kept.TELEGRAM_API_HASH}`, ...klipy],
    said: `  Telegram: built with the app id in ~/.config/ghostmessaging/telegram.env${andKlipy}`,
  };
}
