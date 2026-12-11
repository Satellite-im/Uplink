/**
 * app.satellite.im: the app in a browser at an address of its own, apart from satellite.im's pages and the relay's
 * own answers there (/link, /files, /market), so nothing slipped into one of those can read what the app keeps in the
 * browser (docs/OPEN_NETWORK.md, part 6); until that name has a DNS record, the app is at satellite.im/app.
 * tool/build-web.mjs --app builds it, naming satellite.im's hub; tool/deploy-site.mjs --app ships it, with the block
 * that serves it. (gogho.st until 2026-12-04, Matt: "we should migrate everything through our satellite.im domain".)
 */
import { readFileSync } from 'node:fs';

export const APP_HOST = 'app.satellite.im';

/** The hub the app's build speaks to (lib/web/app.dart: hubFor, GHOST_WEB_HUB). */
export const APP_HUB = 'wss://satellite.im/hub';

/** Where the box keeps its files, swapped in whole as the site's are. */
export const APP_DIR = '/opt/ghost-sms-app';

/** A hub a build may name: wss to any host, or ws to this machine (for trying a build against a relay here). */
export const goodHub = (hub) => /^wss:\/\/[a-z0-9.-]+(:\d{1,5})?\/[A-Za-z0-9._~/-]*$/.test(hub) || /^ws:\/\/(127\.0\.0\.1|localhost)(:\d{1,5})?\/[A-Za-z0-9._~/-]*$/.test(hub);

const META = /<meta http-equiv="Content-Security-Policy" content="([^"]+)">/;

/** The policy a page's `<meta>` gives, from [html]; null where it gives none. */
export const policyOf = (html) => META.exec(html)?.[1] ?? null;

/**
 * What the page sends to beside [hub], over plain HTTP from the page itself (lib/web/http.dart), where the hub is at
 * another address than the page: feedback to the hub's server (lib/feedback/feedback_api.dart feedbackUrlFor), a
 * report to Uplink's review there where the hub is Uplink's own (lib/market/market_api.dart
 * marketIsOwn, marketUrlFor; lib/ui/report_sheet.dart reportsGoFromHere: a page made for another relay sends none),
 * and a Files space's files, from a build with them (lib/files/files_http_web.dart; FilesApi.baseFor: the hub's
 * server, `/files/`). A build without Files spaces never asks there; the one policy serves both, so the site's block
 * needn't change with the build. And a deal room's links (relay/lib/shares.dart): `/share` to make one or list them,
 * `/share/` for one's views, taking it back and its time to run out. And Stardust for running a relay, always from
 * Uplink's own relay, which keeps Stardust (lib/net/relay_rewards.dart, relay/lib/rewards.dart). And usage events, through
 * the hub's relay (`/usage`). The relay must also let the page's address read the answers (relay/lib/relay.dart,
 * GHOST_APP_ORIGIN).
 */
export function sentBeside(hub) {
  const u = new URL(hub);
  const at = `${u.protocol === 'wss:' ? 'https:' : 'http:'}//${u.host}${u.pathname.replace(/\/hub$/, '').replace(/\/$/, '')}`;
  const own = ['satellite.im', 'gogho.st', 'ghost-sms.com'].includes(u.hostname);
  // Usage events go through the hub's relay (lib/analytics/analytics.dart, Analytics.usageUrl; relay/lib/usage_pass.dart),
  // never to PostHog straight. PostHog's own address stays for the marketing site's visits (site/stats.js), which are
  // held to this policy too. Stardust sent to a friend and its receipts go to the page's own relay (lib/souls/souls_send.dart,
  // sharedHubHere), as Files and feedback do.
  return [...(own ? [`${at}/market/abuse`] : []), `${at}/feedback`, `${at}/files/`, `${at}/share`, `${at}/share/`, `${at}/usage`, `${at}/souls/`, 'https://satellite.im/rewards', 'https://satellite.im/rewards/', 'https://us.i.posthog.com/batch/'];
}

/** connect-src for a build that names [hub]: the page's own address, the hub, and what it sends beside it. */
export const connectFor = (hub) => `connect-src 'self' ${[hub, ...sentBeside(hub)].join(' ')}`;

/** [policy] with connect-src the page's own address, [hub] and what it sends beside it ([connectFor]): what a build
 * that names its hub is held to. */
export function withHub(policy, hub) {
  const parts = policy.split(';').map((p) => p.trim());
  const at = parts.findIndex((p) => p.split(' ')[0] === 'connect-src');
  if (at < 0 || parts[at] !== "connect-src 'self'") throw new Error(`the page's policy has no plain connect-src 'self' to name the hub in (${policy}).`);
  parts[at] = connectFor(hub);
  return parts.join('; ');
}

/** [html] with its policy's connect-src naming [hub] ([withHub]). */
export function pageWithHub(html, hub) {
  const policy = policyOf(html);
  if (policy == null) throw new Error('the page has no Content-Security-Policy.');
  return html.replace(META, `<meta http-equiv="Content-Security-Policy" content="${withHub(policy, hub)}">`);
}

/** The policy of the app's build, as the page in web/ (under [root]) says it with satellite.im's hub. */
export function appPolicy(root) {
  const policy = policyOf(readFileSync(`${root}/web/index.html`, 'utf8'));
  if (policy == null) throw new Error('web/index.html has no Content-Security-Policy.');
  return withHub(policy, APP_HUB);
}
