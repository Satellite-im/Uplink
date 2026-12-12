#!/usr/bin/env node
/**
 * Ships satellite.im (gogho.st from 2026-11-15 to 2026-12-04, and ghost-sms.com before), Uplink's site (site/), to the
 * box in one ssh session, as Ghost Keyboard's
 * tool/deploy-site.mjs ships ghostkbd.com (Matt, 2026-11-13: "serve it over ghost-sms.com I'll point the domain to
 * the same server ghost kbd uses").
 *
 *   node tool/deploy-site.mjs            the site's files into /opt/ghost-sms-site
 *   node tool/deploy-site.mjs --caddy    that, and the site's block written to /etc/caddy/Caddyfile: added, or put in
 *                                        place of the one there. Needed once, and again when the block below changes.
 *   node tool/deploy-site.mjs --app build/web-app
 *                                        the site, and the app in a browser (tool/build-web.mjs --app) into
 *                                        /opt/ghost-sms-app, swapped in whole as the site is, for satellite.im/app
 *   node tool/deploy-site.mjs --admin build/web-admin
 *                                        the site, and Uplink Admin in a browser (tool/build-web.mjs --admin) into
 *                                        /opt/ghost-sms-app/admin, for satellite.im/app/admin/: inside the app's folder,
 *                                        under its block and headers, so no block changes. Swapped in whole; an --app
 *                                        without it carries the admin there over to the new app folder
 *   node tool/deploy-site.mjs --print    the script the box would run, and nothing sent (with the others: what they do)
 *
 * THE APP IN A BROWSER is at satellite.im/app, and will be at an address of its own, app.satellite.im (APP_BLOCK below,
 * tool/lib/web_site.mjs), once that name has a DNS record: never under satellite.im's pages, which have scripts written
 * into them and whose /join takes an address to dial, nor beside the relay's
 * /link, /files and /market, so nothing slipped into any of those can read what the app keeps in the browser. Its block
 * sends every header in tool/web/headers.json (test/web_build_test.dart holds it to that list, and the page's own
 * policy), and answers /clear-site-data with `Clear-Site-Data: "storage"`, which the page asks for as it signs out or
 * is removed, to the page itself alone (`Sec-Fetch-Site: same-origin`; from anywhere else a link to it would sign the
 * person out). Its DNS record is the owner's to add, and --caddy is to be run after it exists: the box writes the block
 * only once app.satellite.im points at it (Caddy's retries for a certificate it can't get yet back off for hours), and
 * then asks app.satellite.im itself, as a visitor would, for the page, a 404 and the worker (and /clear-site-data, from the
 * page and from another site), and puts the Caddyfile back if any header on the list is missing. Run while its DNS
 * can't be checked, --caddy leaves the app's block as it is. No Caddy runs on the computer this is shipped from: the box is where it is
 * checked.
 *
 * WHAT SHIPS IS A COPY of site/ made for readers that don't run its scripts, search engines and AI crawlers
 * (tool/lib/site_ship.mjs): its pages without their HTML comments, and the home page with the versions out now (read
 * from the live feeds) written in. The live pages differ from site/'s by those alone: compare the live site with
 * `node tool/lib/site_ship.mjs site <folder>`'s copy, not with site/.
 *
 * The download and its version are the release's own files (/ghost-messaging.apk and /apk.json, served from
 * /opt/ghost-sms-release by the block), so a release (tool/release.mjs) updates this site's download with nothing to
 * do here. INSTALLED COPIES UPDATE FROM THOSE TWO ADDRESSES (Updater.BASE), under satellite.im and, for copies from
 * before 2026-12-04, under gogho.st and ghost-sms.com: a block under which they stop answering is put back, never kept.
 *
 * It reaches the box through tool/lib/box.mjs, its login read from ~/.config/uplink/release.env, as tool/release.mjs
 * does. THE CADDYFILE IS
 * SHARED (attack.fm, ghostmarkdown.com, ghostkbd.com and more), so --caddy is glyph's scripts/deploy-landing.mjs
 * procedure, line for line: it touches only this site's own blocks (satellite.im's, gogho.st's, ghost-sms.com's,
 * app.satellite.im's, and deepspaceshipping.co's and uplinkmessenger.com's, which serve the site themselves); a timestamped backup; every other site asked
 * for its page before; the block written; `caddy validate`; a reload; every other site asked again; a failed
 * validate, or any site answering differently, puts the backup back. Caddy gets the certificate by itself, once the
 * domain's DNS points at the box. The box counts logins: this spends one.
 */
import { spawnSync } from 'node:child_process';
import { cpSync, existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, symlinkSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { sdkRoute } from './lib/sdk_route.mjs';
import { APP_DIR, APP_HOST, APP_HUB, appPolicy, policyOf } from './lib/web_site.mjs';

/** The headers both of the app's addresses send (test/web_build_test.dart and relay/test/web_app_test.dart hold to it). */
const HEADERS = JSON.parse(readFileSync(join(dirname(fileURLToPath(import.meta.url)), 'web', 'headers.json'), 'utf8'));

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const SITE_DIR = join(ROOT, 'site');
// What the site serves but this repository does not hold, because the repository is public and these are not ours to
// pass on: a folder outside the checkout, laid over site/ as it ships (its paths are in site/'s .gitignore, so a
// checkout it was laid over is no dirtier for it). Today it is the hero's phone, model/duo.bin, which
// tool/hero3d-model.py packs; without it the hero draws a plain phone of its own. UPLINK_SITE_PRIVATE says another folder.
const SITE_PRIVATE = process.env.UPLINK_SITE_PRIVATE || join(homedir(), '.config', 'mattssoftware', 'uplink-site-private');
const SITE = '/opt/ghost-sms-site';
const RELEASE = '/opt/ghost-sms-release';
const APK = 'ghost-messaging.apk';
// The Mac app's (tool/release-mac.mjs): what an installed copy reads, and the zip it updates itself from.
const MAC_ZIP = 'ghost-messaging-mac.zip';
// The Mac download as the site offers it, a notarised disk image (tool/release-mac.mjs; Matt, 2026-11-19: "deploy it from a dmg").
const MAC_DMG = 'ghost-messaging-mac.dmg';
// The site's first address (Matt, 2026-12-04: "we should migrate everything through our satellite.im domain and
// depricate all satellite.im ones"): the site, its docs, the downloads, the relay and every page an app's link opens.
const DOMAIN = 'satellite.im';
// Its first address from 2026-11-15 (Matt: "I got the domain gogho.st hooked up the box, please update all the links in
// app and everything to point through that domain instead of the ghost-sms one also point that domain to the website").
// It still answers what copies installed before 2026-12-04 ask of it - their updates and the relay - and Android's App
// Links file, which Android checks for the gogho.st links copies from before open themselves. Anything else there,
// the pages links from before open among them, goes to the same address on satellite.im, where the browser keeps the
// part of the link after `#`.
const FORMER = 'gogho.st';
// The site's first address before that. It still answers what copies installed before 2026-11-15 ask of it - their
// updates and the relay - and the relay's sign-in pages (/link/*, whose addresses Discord, X and Telegram were given);
// anything else there goes to the same address on satellite.im.
const OLD = 'ghost-sms.com';
// Other names the site answers under itself, the same pages with nothing sent on (Matt, 2026-11-27: "update the box so
// satellite.im and deepspaceshipping.co don't redirect simply serve the uplink page"). satellite.im was one of them until
// it became the site's first address (DOMAIN, 2026-12-04). A name's DNS has to point at the box (as satellite.im's does)
// before Caddy can get it a certificate, so each gets its block only once it does (alsoBlock, and ALSO_IN on the box).
// uplinkmessenger.com joined them on 2026-12-08 (Matt: "wire up uplinkmessenger.com in gandi to point to satellite.im so
// we can use uplinkmessenger.com instead in the future"), its A record at Gandi pointed at the box that day and its www a
// CNAME to it; the apps' links and addresses stay satellite.im's (lib/site.dart) until the name is moved over to.
const ALSO = ['deepspaceshipping.co', 'uplinkmessenger.com'];
// The one of them the other official relays are named under (<code>.deepspaceshipping.co, lib/net/official_relays.dart):
// only its block answers for sea.<name> as well. Another name has no sea. record, and Caddy would keep asking for a
// certificate it can't get.
const RELAYS_NAME = 'deepspaceshipping.co';
// Uplink Relay, the circle relay that runs with Uplink closed (tool/release-relay-apps.mjs --publish puts them beside the
// release's own): the Mac's window, the server program for a Mac and Linux, and what they are.
const RELAY_APPS = '/uplink-relay-mac.dmg /uplink-relay-server-macos-arm64.zip /uplink-relay-server-linux-x64.tar.gz /uplink-relay-server-linux-arm64.tar.gz /relay-apps.json';
// The Mac app for one kind of processor each (tool/release-mac.mjs --thin; Matt, 2026-12-11: "Two downloads"), and the
// helpers a computer fetches when a network is first switched on (tool/release-helpers.mjs; lib/inbox/helper_store.dart),
// each kept under its own SHA-256 with its licence and where its source is beside it.
const MAC_THIN = '/ghost-messaging-mac-arm64.zip /ghost-messaging-mac-arm64.dmg /ghost-messaging-mac-x64.zip /ghost-messaging-mac-x64.dmg';
const HELPERS = '/helpers/*';
// Uplink Admin for every computer (tool/release-admin.mjs --publish), linked from /docs/uplink-admin/#download. Kept with
// the release's files and linked into each copy of the site, as the newsletter's count is, so no block names them.
const ADMIN_APPS = ['uplink-admin-mac.dmg', 'uplink-admin-setup.exe', 'uplink-admin-linux.deb', 'uplink-admin-linux-x64.tar.gz', 'admin-apps.json'];
// The release's own files, as every block that serves them names them.
const RELEASED = `/${APK} /apk.json /${MAC_ZIP} /${MAC_DMG} ${MAC_THIN} ${HELPERS} /mac.json /ghost-messaging-setup.exe /windows.json /ghost-messaging-linux.deb /ghost-messaging-linux-x64.tar.gz /linux.json ${RELAY_APPS}`;
// The downloads by Uplink's name (GMFB-121, tintin: "for windows it downloads ghost-messaging-setup.exe should be renamed
// to uplink setup"; Matt, 2026-12-03: "All downloads"): each the same file as its old name, which the release scripts
// still write and installed copies still update from. A browser names a download after its address, so these are what
// people get. Each block rewrites them before its handlers, so they are served as the old names are.
const RENAMED = {
  '/uplink.apk': `/${APK}`,
  '/uplink-mac.dmg': `/${MAC_DMG}`,
  '/uplink-mac-apple-silicon.dmg': '/ghost-messaging-mac-arm64.dmg',
  '/uplink-mac-intel.dmg': '/ghost-messaging-mac-x64.dmg',
  '/uplink-mac.zip': `/${MAC_ZIP}`,
  '/uplink-setup.exe': '/ghost-messaging-setup.exe',
  '/uplink-linux.deb': '/ghost-messaging-linux.deb',
  '/uplink-linux-x64.tar.gz': '/ghost-messaging-linux-x64.tar.gz',
  '/uplink-keys.zip': '/ghost-messaging-keys.zip',
};
const RENAMES = Object.entries(RENAMED).map(([to, from]) => `\trewrite ${to} ${from}`).join('\n');
const args = process.argv.slice(2);
const withCaddy = args.includes('--caddy');
const printOnly = args.includes('--print');
const fail = (message) => { console.error(`x ${message}`); process.exit(1); };
const appAt = args.indexOf('--app');
if (appAt >= 0 && (appAt + 1 >= args.length || args[appAt + 1].startsWith('--'))) fail('--app takes the built folder: node tool/build-web.mjs --app, then --app build/web-app.');
const APP_BUILD = appAt >= 0 ? resolve(args[appAt + 1]) : null;
const adminAt = args.indexOf('--admin');
if (adminAt >= 0 && (adminAt + 1 >= args.length || args[adminAt + 1].startsWith('--'))) fail('--admin takes the built folder: node tool/build-web.mjs --admin, then --admin build/web-admin.');
const ADMIN_BUILD = adminAt >= 0 ? resolve(args[adminAt + 1]) : null;
// The site goes under site/ in the tarball, beside the app's or the admin's build, where either is shipped.
const SPLIT = Boolean(APP_BUILD || ADMIN_BUILD);

// The app's policy: the page's own (web/index.html) with satellite.im's hub, and frame-ancestors, which only a header
// can say. Written out in APP_BLOCK, where a test reads it (test/web_build_test.dart), and held here to the page.
const APP_CSP = "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self'; media-src 'self' data: blob:; connect-src 'self' wss://satellite.im/hub https://satellite.im/market/abuse https://satellite.im/feedback https://satellite.im/files/ https://satellite.im/share https://satellite.im/share/ https://satellite.im/usage https://satellite.im/souls/ https://satellite.im/rewards https://satellite.im/rewards/ https://us.i.posthog.com/batch/; manifest-src 'self'; base-uri 'self'; form-action 'none'; frame-src 'none'; object-src 'none'; frame-ancestors 'none'";
// Checked on every run: a page whose policy changed and a block that still sends the old one would leave the app on
// satellite.im/app held to a policy it no longer has.
const wantCsp = `${appPolicy(ROOT)}; frame-ancestors 'none'`;
if (wantCsp !== APP_CSP) {
  fail(`web/index.html's policy has changed, and the app's block in tool/deploy-site.mjs still sends the old one, so nothing was shipped (not the site either). Put this in APP_CSP, near the top of tool/deploy-site.mjs:\n  ${wantCsp}\nthen run flutter test test/web_build_test.dart, which holds the block to the page, and this again.`);
}

// The built app, checked before anything is sent: the page at its top, made for satellite.im (served from /app/ or /,
// speaking to satellite.im's hub, its policy the block's), and its files all plain ones.
if (APP_BUILD) {
  if (!existsSync(join(APP_BUILD, 'index.html'))) fail(`No index.html in ${APP_BUILD}: build it with node tool/build-web.mjs --app.`);
  const page = readFileSync(join(APP_BUILD, 'index.html'), 'utf8');
  // Served from / (app.satellite.im, once its DNS record exists) or from /app/ (satellite.im/app, as gogho.st/app was
  // Matt's choice of 2026-11-23 while it doesn't): the one folder is both, so it is built for the one in use (--base
  // /app/ for satellite.im/app).
  if (!page.includes('<base href="/">') && !page.includes('<base href="/app/">')) fail(`${APP_BUILD} was built to be served from another folder than / or /app/: build it with node tool/build-web.mjs --app, or --base /app/ --hub wss://satellite.im/hub for satellite.im/app.`);
  if (`${policyOf(page)}; frame-ancestors 'none'` !== APP_CSP) fail(`${APP_BUILD}'s page has another policy than the app's block sends (built for another hub than ${APP_HUB}, or before the page's policy last changed?): build it again with node tool/build-web.mjs --app.`);
  if (!readdirSync(APP_BUILD).some((n) => /^main\.dart\.[0-9a-f]{8,}\.js$/.test(n))) fail(`${APP_BUILD} has no main.dart.<hash>.js: it is not what tool/build-web.mjs builds.`);
  // The fonts for letters outside the app's own (tool/web/fallback-fonts.mjs): shipped without them, Chinese, Japanese,
  // Korean, Arabic, Devanagari, mathematics and the rest are drawn as boxes. Said, not refused.
  if (!existsSync(join(APP_BUILD, 'fallback-fonts'))) {
    console.log(`! ${APP_BUILD} has no fallback fonts: on satellite.im/app, letters outside the app's own fonts (Chinese, Japanese, Korean, Arabic, Devanagari, mathematics, some symbols) will be drawn as boxes. node tool/web/fallback-fonts.mjs --fetch (it asks fonts.gstatic.com for them, once) and its licence in build/fallback-fonts/OFL.txt, then node tool/build-web.mjs --app again.`);
  }
}

// Uplink Admin's build, held as the app's is: served from /app/admin/, under the app's block, so its page's policy is
// the block's.
if (ADMIN_BUILD) {
  if (!existsSync(join(ADMIN_BUILD, 'index.html'))) fail(`No index.html in ${ADMIN_BUILD}: build it with node tool/build-web.mjs --admin.`);
  const page = readFileSync(join(ADMIN_BUILD, 'index.html'), 'utf8');
  if (!page.includes('<base href="/app/admin/">')) fail(`${ADMIN_BUILD} was not built to be served from /app/admin/: build it with node tool/build-web.mjs --admin.`);
  if (!page.includes('<title>Uplink Admin</title>')) fail(`${ADMIN_BUILD} is not Uplink Admin's build: build it with node tool/build-web.mjs --admin.`);
  if (`${policyOf(page)}; frame-ancestors 'none'` !== APP_CSP) fail(`${ADMIN_BUILD}'s page has another policy than the app's block sends: build it again with node tool/build-web.mjs --admin.`);
  if (!readdirSync(ADMIN_BUILD).some((n) => /^main\.dart\.[0-9a-f]{8,}\.js$/.test(n))) fail(`${ADMIN_BUILD} has no main.dart.<hash>.js: it is not what tool/build-web.mjs builds.`);
}

if (!existsSync(join(SITE_DIR, 'index.html'))) fail('No site/index.html to ship.');
// The App Links file goes with the rest (the tarball takes dot folders too): without it, installed copies stop
// opening satellite.im/join (and gogho.st/join) links straight away the next time Android checks.
if (!existsSync(join(SITE_DIR, '.well-known', 'assetlinks.json'))) fail('No site/.well-known/assetlinks.json to ship.');

// www answers with a redirect to the bare name. The release's two files come from the release's own folder; every
// other address is the site's. Nothing is cached hard: the site is small and changes with the app.
const BLOCK = `
${DOMAIN} {
	encode zstd gzip
	# The release's own files (tool/release.mjs, tool/release-mac.mjs), so a release updates this site's download
	# and version. Installed copies update from these addresses (the phone's Updater.BASE, the Mac's macFeed): they
	# must never stop answering.
${RENAMES}
	@release path ${RELEASED}
	handle @release {
		root * ${RELEASE}
		header Cache-Control "no-cache"
		file_server
	}
	# Partnership requests from the Partners page (site/partners, tool/deploy-partners.mjs): the form's JSON, passed to
	# the small service on this box that files it on a Notion board. The port is tool/deploy-partners.mjs's PORT.
	@partners path /partners/send
	handle @partners {
		request_body {
			max_size 32KB
		}
		reverse_proxy 127.0.0.1:18796
	}
	# The relay (relay/, tool/deploy-relay.mjs): a phone and the computer it is paired with at /relay/<channel>, and
	# the hub two people's apps find each other through at /hub. WebSockets, passed to the service on this box.
	# The port is tool/deploy-relay.mjs's PORT: the two must agree. /link/* is the same service's pages for signing
	# in with a network to link an account (relay/lib/handles.dart, docs/me.md): what Discord, X and Telegram send
	# a person back to.
	@relay path /hub /hop /relay/* /link/* /word/*
	handle @relay {
		reverse_proxy 127.0.0.1:18787
	}
	# Someone's add-me link (satellite.im/add/maya; GMFB-34, site/add/index.html): one page for every username.
	@add path_regexp add ^/add/@?[A-Za-z0-9._]+/?$
	handle @add {
		root * ${SITE}
		header Cache-Control "no-cache"
		rewrite * /add/index.html
		file_server
	}
	# A circle's invite word (satellite.im/c/bookclub; relay/lib/invite_words.dart, site/c/index.html): one page for every
	# word, which asks the relay's /word/<hash> above for the circle's sealed link and opens it.
	@word path_regexp word ^/c/[A-Za-z0-9-]+/?$
	handle @word {
		root * ${SITE}
		header Cache-Control "no-cache"
		rewrite * /c/index.html
		file_server
	}
	# Files spaces' sealed files (relay/lib/files.dart): plain HTTP to the same service. A file goes up in pieces of at
	# most 8 MB (the relay's maxBody), so no request needs more than this; a download streams back with Range. Not
	# buffered here either way: flush_interval -1 passes each piece on as it comes.
	# Timeouts (Matt, 2026-11-17: "Finish the missing pieces that went unfinished"): the relay must be reached at once,
	# and must answer within two minutes of a request's last byte arriving (it answers a piece once it has it, a log
	# page or a delete at once). Neither runs while a body is still coming, so a slow phone's 8 MB piece is not cut
	# off. A body that stops coming is the relay's to end (files.dart's bodyPause, 30 s without a byte): Caddy's own
	# read_body timeout is for every site on this box, not one route, so it is not set here.
	# The Marketplace (relay/lib/market.dart) is the same service's too: a body that stops coming is the market's to end
	# (60 s for the whole of one, 30 s without a byte), for the same reason. 10MiB, not 10MB: Caddy reads MB as 1,000,000 bytes, and
	# the relay holds Files' pieces and the market's bodies to 10 << 20 = 10,485,760 bytes, which a body between the two
	# passed there and was cut here (review, 2026-11-20).
	@files path /files /files/* /share /share/* /rewards /rewards/* /feedback /bounty /souls/* /market /market/* /peek /peek/* /usage /chain /mesh /vpn /vpn/* /stardust /stardust/*
	handle @files {
		request_body {
			max_size 10MiB
		}
		reverse_proxy 127.0.0.1:18787 {
			flush_interval -1
			transport http {
				dial_timeout 5s
				response_header_timeout 2m
			}
		}
	}
	# The app in a browser under /app/ (Matt, 2026-11-23: "Deploy the website version as a open in browser option on
	# the website", choosing the site's /app over waiting for a DNS record of its own): the same folder, headers and
	# answers as APP_BLOCK below, the prefix taken off.
	redir /app /app/ permanent
	@appclear {
		path /app/clear-site-data
		header Sec-Fetch-Site same-origin
	}
	handle @appclear {
		header Clear-Site-Data "\\"storage\\""
		header Cache-Control "no-store"
		respond 204
	}
	handle_path /app/* {
		root * ${APP_DIR}
		header {
			Content-Security-Policy "${APP_CSP}"
			X-Frame-Options "DENY"
			X-Content-Type-Options "nosniff"
			Referrer-Policy "no-referrer"
			Cross-Origin-Opener-Policy "same-origin"
			Cross-Origin-Resource-Policy "same-origin"
			Permissions-Policy "camera=(self), microphone=(self), geolocation=(), display-capture=()"
		}
		@apphashed path_regexp apphashed \\.[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]+\\.[A-Za-z0-9]+$
		handle @apphashed {
			header Cache-Control "public, max-age=31536000, immutable"
			file_server {
				precompressed br gzip
				hide .*
			}
		}
		handle {
			header Cache-Control "no-cache"
			file_server {
				precompressed br gzip
				hide .*
			}
		}
	}
	# Android App Links (site/.well-known/assetlinks.json): what Android reads to open satellite.im/join links in the app
	# straight away (Matt, 2026-11-17: invites texted to contacts). It must answer 200 as application/json, with no
	# redirect, so it is served here by itself.
	@assetlinks path /.well-known/assetlinks.json
	handle @assetlinks {
		root * ${SITE}
		header Content-Type "application/json"
		header Cache-Control "no-cache"
		file_server
	}
	# The example plugins the docs link (docs-src/examples/*.uplinkplugin): a ghost-plugin/1 file is JSON, which Caddy
	# can't tell from the extension, so without this a download, or a fetch that doesn't take gzip, came with no type.
	@plugins path *.uplinkplugin *.ghostplugin
	handle @plugins {
		root * ${SITE}
		header Content-Type "application/json"
		header Cache-Control "no-cache"
		header X-Content-Type-Options "nosniff"
		header Referrer-Policy "strict-origin-when-cross-origin"
		file_server
	}
${sdkRoute(SITE)}	handle {
		root * ${SITE}
		header Cache-Control "no-cache"
		header X-Content-Type-Options "nosniff"
		header Referrer-Policy "strict-origin-when-cross-origin"
		file_server
	}
}
www.${DOMAIN} {
	redir https://${DOMAIN}{uri} permanent
}
${FORMER} {
	encode zstd gzip
	# What copies installed before 2026-12-04 ask of gogho.st: their updates (the phone's Updater.BASE, the computers'
	# feeds) and the relay, as under ${DOMAIN}. They must never stop answering.
${RENAMES}
	@release path ${RELEASED}
	handle @release {
		root * ${RELEASE}
		header Cache-Control "no-cache"
		file_server
	}
	@relay path /hub /hop /relay/* /link/* /word/*
	handle @relay {
		reverse_proxy 127.0.0.1:18787
	}
	@files path /files /files/* /share /share/* /rewards /rewards/* /feedback /bounty /souls/* /market /market/* /peek /peek/* /usage /chain /mesh /vpn /vpn/* /stardust /stardust/*
	handle @files {
		request_body {
			max_size 10MiB
		}
		reverse_proxy 127.0.0.1:18787 {
			flush_interval -1
			transport http {
				dial_timeout 5s
				response_header_timeout 2m
			}
		}
	}
	# The app in a browser that was opened at gogho.st/app before it moved, signing out: what that page keeps is
	# satellite.im's, so it is cleared from here, to the page itself alone, as under ${DOMAIN}/app.
	@appclear {
		path /app/clear-site-data
		header Sec-Fetch-Site same-origin
	}
	handle @appclear {
		header Clear-Site-Data "\\"storage\\""
		header Cache-Control "no-store"
		respond 204
	}
	# Android App Links: copies from before open gogho.st's /join, /c/ and /add/ themselves, and Android checks this
	# file under satellite.im for them. Served here itself: a redirect fails the check.
	@assetlinks path /.well-known/assetlinks.json
	handle @assetlinks {
		root * ${SITE}
		header Content-Type "application/json"
		header Cache-Control "no-cache"
		file_server
	}
	# Everything else, the site's pages and the pages links from before open: the same address on ${DOMAIN}. A browser
	# keeps the part after # across the redirect, so an invite's, an add-me link's or a deal room's still arrives.
	handle {
		redir https://${DOMAIN}{uri} permanent
	}
}
www.${FORMER} {
	redir https://${DOMAIN}{uri} permanent
}
${OLD} {
	encode zstd gzip
${RENAMES}
	@release path ${RELEASED}
	handle @release {
		root * ${RELEASE}
		header Cache-Control "no-cache"
		file_server
	}
	@relay path /hub /hop /relay/* /link/*
	handle @relay {
		reverse_proxy 127.0.0.1:18787
	}
	# Files, feedback and the Marketplace (relay/lib/market.dart), as above; a body that stops coming is the market's to end.
	@files path /files /files/* /share /share/* /rewards /rewards/* /feedback /bounty /souls/* /market /market/* /peek /peek/* /usage /chain /mesh /vpn /vpn/* /stardust /stardust/*
	handle @files {
		request_body {
			max_size 10MiB
		}
		reverse_proxy 127.0.0.1:18787 {
			flush_interval -1
			transport http {
				dial_timeout 5s
				response_header_timeout 2m
			}
		}
	}
	handle {
		redir https://${DOMAIN}{uri} permanent
	}
}
www.${OLD} {
	redir https://${DOMAIN}{uri} permanent
}
`;

// One of the site's other names (ALSO). deepspaceshipping.co is where the apps reach the backend (Matt, 2026-12-05:
// "deepspaceshipping.co which will be the domain name for all backend actions and updates"; lib/site.dart backendHost):
// the relay's hub and pairing channels, its plain HTTP (Files, the Marketplace, rewards and the rest)
// and the release's files, all passed to the same services as ${DOMAIN}'s block passes them, not sent on (a WebSocket
// can't follow a redirect). sea.<name> (RELAYS_NAME's alone) is this box under the name the other relays' (<code>.<name>) go by. What can
// only be ${DOMAIN}'s goes there: the app in a browser (its page's policy, and the account a browser keeps, are
// ${DOMAIN}'s) and the pages an app's link opens (an invite, an add-me link, a circle's word, a pairing code: the apps
// write those links with ${DOMAIN}). Anything else is the site's own page under the name.
const alsoBlock = (name) => `
${name === RELAYS_NAME ? `${name}, sea.${name}` : name} {
	encode zstd gzip
${RENAMES}
	@release path ${RELEASED}
	handle @release {
		root * ${RELEASE}
		header Cache-Control "no-cache"
		file_server
	}
	# Partnership requests from the Partners page (site/partners, tool/deploy-partners.mjs): the form's JSON, passed to
	# the small service on this box that files it on a Notion board. The port is tool/deploy-partners.mjs's PORT.
	@partners path /partners/send
	handle @partners {
		request_body {
			max_size 32KB
		}
		reverse_proxy 127.0.0.1:18796
	}
	@vpnnode path /vpn-node/*
	handle @vpnnode {
		reverse_proxy 127.0.0.1:18790
	}
	@relay path /hub /hop /relay/* /link/* /word/*
	handle @relay {
		reverse_proxy 127.0.0.1:18787
	}
	@files path /files /files/* /share /share/* /rewards /rewards/* /feedback /bounty /souls/* /market /market/* /peek /peek/* /usage /chain /mesh /vpn /vpn/* /stardust /stardust/*
	handle @files {
		request_body {
			max_size 10MiB
		}
		reverse_proxy 127.0.0.1:18787 {
			flush_interval -1
			transport http {
				dial_timeout 5s
				response_header_timeout 2m
			}
		}
	}
	@main path /app /app/* /join /join/* /add /add/* /c /c/* /pair /pair/* /d /d/*
	handle @main {
		redir https://${DOMAIN}{uri}
	}
${sdkRoute(SITE)}	handle {
		root * ${SITE}
		header Cache-Control "no-cache"
		header X-Content-Type-Options "nosniff"
		header Referrer-Policy "strict-origin-when-cross-origin"
		file_server
	}
}
`;
// Its www, sent to the name itself, where that has a DNS record of its own pointing here.
const alsoWwwBlock = (name) => `
www.${name} {
	redir https://${name}{uri} permanent
}
`;

// The app in a browser at an address of its own (tool/lib/web_site.mjs): its files and nothing else, every answer
// with the headers in tool/web/headers.json (test/web_build_test.dart reads this block and holds it to that list and
// to the page's policy). It speaks to satellite.im's hub, which its build names and its policy allows, and to nothing
// else. A file named by its hash (main.dart.<hash>.js) is kept a year; everything else is asked for again each time.
// Each file is sent packed where the build packed it beforehand (.br, .gz beside it), and a name starting with a dot
// (.last_build_id) is never sent.
const APP_BLOCK = `
${APP_HOST} {
	root * ${APP_DIR}
	header {
		Content-Security-Policy "${APP_CSP}"
		X-Frame-Options "DENY"
		X-Content-Type-Options "nosniff"
		Referrer-Policy "no-referrer"
		Cross-Origin-Opener-Policy "same-origin"
		Cross-Origin-Resource-Policy "same-origin"
		Permissions-Policy "camera=(self), microphone=(self), geolocation=(), display-capture=()"
		Strict-Transport-Security "max-age=31536000"
	}
	@clear {
		path /clear-site-data
		header Sec-Fetch-Site same-origin
	}
	handle @clear {
		header Clear-Site-Data "\\"storage\\""
		header Cache-Control "no-store"
		respond 204
	}
	@hashed path_regexp hashed \\.[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]+\\.[A-Za-z0-9]+$
	handle @hashed {
		header Cache-Control "public, max-age=31536000, immutable"
		file_server {
			precompressed br gzip
			hide .*
		}
	}
	handle {
		header Cache-Control "no-cache"
		file_server {
			precompressed br gzip
			hide .*
		}
	}
}
`;

// What app.satellite.im must answer with on the page, a 404 and the worker, as `name: value` lines: every header on
// tool/web/headers.json's list, the policy, HSTS and no-cache. The box checks them as a visitor gets them, once the
// block is live, and puts the Caddyfile back where any is missing (it was written and checked as text alone before:
// no Caddy runs on the computer this is shipped from).
const APP_WANTED = [...Object.entries({ ...HEADERS.every, ...HEADERS.app }).map(([name, value]) => `${name}: ${value}`), `Content-Security-Policy: ${APP_CSP}`];
// And the one answer the page asks for as it signs out or is removed (lib/web/browser_web.dart, the relay's own in
// relay/lib/web_app.dart): APP_BLOCK's @clear. Only to the page itself (`Sec-Fetch-Site: same-origin`): from anywhere
// else it is a file that isn't there, or any link to it would sign the person out (third review, A2).
const CLEAR_PATH = 'clear-site-data';
const CLEAR_WANTED = 'Clear-Site-Data: "storage"';

// Every name's block is this site's (app.satellite.im's too, kept apart from satellite.im's own): each is taken out and
// written again.
const escaped = (name) => name.replaceAll('.', '[.]');
const dom = `(${[DOMAIN, FORMER, OLD, ...ALSO, APP_HOST].map(escaped).join('|')})`;
// The three that are always written again. app.satellite.im's block and each other name's (ALSO) are taken out only where a
// new one goes in: with a name's DNS not pointing here just now (or a lookup that failed for a moment) the block it
// has, if any, stays as it is.
const domCore = [DOMAIN, FORMER, OLD].map(escaped).join('|');
// Run on the box. Reads the site as a tarball on stdin; with --app, the site under site/ and the app under app/.
const REMOTE = `set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
STAGE="$HOME/.ghost-sms-site-stage"
rm -rf "$STAGE"; mkdir -p "$STAGE"; tar xzf - -C "$STAGE"
SRC="$STAGE${SPLIT ? '/site' : ''}"
[ -f "$SRC/index.html" ] || { echo "x the site arrived without its index.html"; exit 1; }
[ -f "$SRC/.well-known/assetlinks.json" ] || { echo "x the site arrived without .well-known/assetlinks.json"; exit 1; }
$SUDO mkdir -p ${SITE}.next
$SUDO rm -rf ${SITE}.next/*
$SUDO cp -a "$SRC"/. ${SITE}.next/
$SUDO chmod -R a+rX ${SITE}.next
# The newsletter's count (tool/deploy-newsletter.mjs), kept outside the site by a timer and linked into each copy of it.
[ -f /var/lib/uplink-newsletter/newsletter.json ] && $SUDO ln -sfn /var/lib/uplink-newsletter/newsletter.json ${SITE}.next/newsletter.json || true
# Uplink Admin's downloads (tool/release-admin.mjs), linked the same way where they are published.
for f in ${ADMIN_APPS.join(' ')}; do
  if [ -f ${RELEASE}/$f ]; then $SUDO ln -sfn ${RELEASE}/$f ${SITE}.next/$f; fi
done
# Swapped in whole, so a visitor never gets a page of one version with scripts of another.
if [ -d ${SITE} ]; then $SUDO rm -rf ${SITE}.old; $SUDO mv ${SITE} ${SITE}.old; fi
$SUDO mv ${SITE}.next ${SITE}
$SUDO rm -rf ${SITE}.old
echo "ok site in ${SITE}: $(ls ${SITE} | tr '\\n' ' ')"
# The app in a browser, for ${APP_HOST}: swapped in whole as the site is, so a page of one build never loads the
# engine or the code of another.
if [ -d "$STAGE/app" ]; then
  [ -f "$STAGE/app/index.html" ] || { echo "x the app arrived without its index.html"; exit 1; }
  $SUDO rm -rf ${APP_DIR}.next
  $SUDO mkdir -p ${APP_DIR}.next
  $SUDO cp -a "$STAGE/app"/. ${APP_DIR}.next/
  # Uplink Admin, in the app's folder: the one there carried over, where none comes with this.
  if [ ! -d "$STAGE/admin" ] && [ -d ${APP_DIR}/admin ]; then $SUDO cp -a ${APP_DIR}/admin ${APP_DIR}.next/admin; fi
  $SUDO chmod -R a+rX ${APP_DIR}.next
  if [ -d ${APP_DIR} ]; then $SUDO rm -rf ${APP_DIR}.old; $SUDO mv ${APP_DIR} ${APP_DIR}.old; fi
  $SUDO mv ${APP_DIR}.next ${APP_DIR}
  $SUDO rm -rf ${APP_DIR}.old
  echo "ok app in ${APP_DIR}: $(find ${APP_DIR} -type f | wc -l | tr -d ' ') files"
fi
# Uplink Admin in a browser, for ${DOMAIN}/app/admin/: swapped in whole inside the app's folder.
if [ -d "$STAGE/admin" ]; then
  [ -f "$STAGE/admin/index.html" ] || { echo "x Uplink Admin arrived without its index.html"; exit 1; }
  $SUDO mkdir -p ${APP_DIR}
  $SUDO rm -rf ${APP_DIR}/admin.next
  $SUDO mkdir -p ${APP_DIR}/admin.next
  $SUDO cp -a "$STAGE/admin"/. ${APP_DIR}/admin.next/
  $SUDO chmod -R a+rX ${APP_DIR}/admin.next
  if [ -d ${APP_DIR}/admin ]; then $SUDO rm -rf ${APP_DIR}/admin.old; $SUDO mv ${APP_DIR}/admin ${APP_DIR}/admin.old; fi
  $SUDO mv ${APP_DIR}/admin.next ${APP_DIR}/admin
  $SUDO rm -rf ${APP_DIR}/admin.old
  echo "ok Uplink Admin in ${APP_DIR}/admin: $(find ${APP_DIR}/admin -type f | wc -l | tr -d ' ') files"
fi
rm -rf "$STAGE"
[ "${withCaddy ? 1 : 0}" = 1 ] || exit 0
CF=/etc/caddy/Caddyfile

# Every site on the Caddyfile, asked for its page on the box itself, by name.
probe() {
  for h in $($SUDO grep -E '^[a-z0-9][a-z0-9.:/, -]*[{]' "$CF" | sed 's/{.*//; s/,/ /g'); do
    h=\${h#http://}; h=\${h#https://}; h=\${h%%:*}
    [ -n "$h" ] || continue
    code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$h:443:127.0.0.1" "https://$h/" || true)
    echo "$h $code"
  done | sort
}
# app.satellite.im's block goes in only once its DNS record points at this box, as satellite.im's does: before that Caddy can't
# get its certificate, and its retries back off for hours, so the app's address would stay without one long after the
# record is made. --caddy is to be run again once the record is there (it says so below).
APP_IP=$(getent ahostsv4 ${APP_HOST} 2>/dev/null | awk 'NR==1 { print $1 }')
SITE_IP=$(getent ahostsv4 ${DOMAIN} 2>/dev/null | awk 'NR==1 { print $1 }')
WITH_APP=0
if [ -n "$APP_IP" ] && [ "$APP_IP" = "$SITE_IP" ]; then WITH_APP=1; else echo "! ${APP_HOST}'s DNS record doesn't point at this box yet (${APP_HOST}: \${APP_IP:-none}, ${DOMAIN}: \${SITE_IP:-none}): its block is left out. Run --caddy again once it does."; fi
# The site's other names (${ALSO.join(', ')}), for the same reason: each gets its block only once its own DNS record
# points at this box, and one that doesn't yet is left as it is. A name's www likewise, apart from the name.
points() { ip=$(getent ahostsv4 "$1" 2>/dev/null | awk 'NR==1 { print $1 }'); [ -n "$ip" ] && [ -n "$SITE_IP" ] && [ "$ip" = "$SITE_IP" ]; }
ALSO_IN=""
for n in ${ALSO.join(' ')}; do
  if points "$n"; then ALSO_IN="$ALSO_IN $n"; else echo "! $n's DNS record doesn't point at this box yet ($n: \${ip:-none}, ${DOMAIN}: \${SITE_IP:-none}): it is left as it is. Point its A record at \${SITE_IP:-the box} and run --caddy again."; fi
done
BACKUP="$CF.bak-$(date +%Y%m%d-%H%M%S)"
$SUDO cp -a "$CF" "$BACKUP"
echo "ok backup $BACKUP"
# What installed copies update from, under the names copies from before know. Where it answered before, it must answer after.
feeds() { for h in ${OLD} ${FORMER}; do for p in /apk.json /${APK}; do curl -s -o /dev/null -w "$h$p %{http_code}\\n" -I --max-time 10 --resolve "$h:443:127.0.0.1" "https://$h$p" || true; done; done; }
FEEDS=$(feeds)
BEFORE=$(probe | grep -v -E '^((www|sea)[.])?${dom} ' || true)
echo "before:"; echo "$BEFORE" | sed 's/^/  /'
restore() { echo "x $1: putting $BACKUP back"; $SUDO cp -a "$BACKUP" "$CF"; $SUDO systemctl reload caddy || true; exit 1; }
# The domain's own blocks out, if they are there - each from its first line to the next brace at the start of a line -
# and the new ones on the end.
# app.satellite.im's block is taken out only where a new one goes in: with its DNS not checked just now (a lookup that failed
# for a moment) the block it has stays, where once --caddy took a live app's block away (third review).
NAMES='${domCore}'
[ "$WITH_APP" = 0 ] || NAMES="$NAMES|${escaped(APP_HOST)}"
for n in $ALSO_IN; do NAMES="$NAMES|$(printf '%s' "$n" | sed 's/[.]/[.]/g')"; done
START="^(www[.])?($NAMES)[ ,{]"
$SUDO awk -v start="$START" '$0 ~ start { skip = 1; next } skip && /^}/ { skip = 0; next } !skip' "$CF" | $SUDO tee "$CF.next" >/dev/null
printf '%s\\n' '${BLOCK.replace(/'/g, "'\\''")}' | $SUDO tee -a "$CF.next" >/dev/null
[ "$WITH_APP" = 0 ] || printf '%s\\n' '${APP_BLOCK.replace(/'/g, "'\\''")}' | $SUDO tee -a "$CF.next" >/dev/null
${ALSO.map((name) => `case " $ALSO_IN " in *" ${name} "*)
  printf '%s\\n' '${alsoBlock(name).replace(/'/g, "'\\''")}' | $SUDO tee -a "$CF.next" >/dev/null
  if points "www.${name}"; then printf '%s\\n' '${alsoWwwBlock(name).replace(/'/g, "'\\''")}' | $SUDO tee -a "$CF.next" >/dev/null; fi ;;
esac`).join('\n')}
# Copied onto the Caddyfile rather than moved over it, so the file keeps its owner and its mode.
$SUDO cp "$CF.next" "$CF"; $SUDO rm -f "$CF.next"
echo "the new blocks:"; $SUDO awk -v start='^(www[.])?${dom}[ ,{]' '$0 ~ start { on = 1 } on { print "  " $0 } on && /^}/ { on = 0 }' "$CF"
$SUDO caddy validate --config "$CF" --adapter caddyfile >/dev/null 2>&1 || restore "caddy validate refused it"
$SUDO systemctl reload caddy || restore "caddy would not reload"
sleep 4
AFTER=$(probe | grep -v -E '^((www|sea)[.])?${dom} ' || true)
echo "after:"; echo "$AFTER" | sed 's/^/  /'
[ "$BEFORE" = "$AFTER" ] || restore "a site answers differently after the reload"
if ! printf '%s\\n' "$FEEDS" | grep -qv ' 200$'; then
  [ "$(feeds)" = "$FEEDS" ] || restore "${OLD}'s or ${FORMER}'s /apk.json or /${APK} no longer answers, and copies installed before update from them"
  echo "ok /apk.json and /${APK} answer as before under ${OLD} and ${FORMER}"
fi
# ${FORMER}'s pages go on to ${DOMAIN}, and Android's App Links file is still served there itself.
[ "$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' --max-time 10 --resolve "${FORMER}:443:127.0.0.1" "https://${FORMER}/docs/" || true)" = "301 https://${DOMAIN}/docs/" ] || restore "https://${FORMER}/docs/ is not sent on to https://${DOMAIN}/docs/"
[ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "${FORMER}:443:127.0.0.1" "https://${FORMER}/.well-known/assetlinks.json" || true)" = 200 ] || restore "https://${FORMER}/.well-known/assetlinks.json no longer answers, and Android checks it for the gogho.st links copies from before open"
echo "ok https://${FORMER}'s pages go on to https://${DOMAIN}, and its App Links file answers there itself"
# Each other name answers the site's own page under itself: the very page ${DOMAIN} gives, not a redirect to it and
# not another site's. A name new to the box waits for its certificate first (two minutes at most).
page() { curl -s --max-time 10 --resolve "$1:443:127.0.0.1" "https://$1/" | sha256sum | awk '{ print $1 }'; }
for n in $ALSO_IN; do
  ok=0
  for i in $(seq 1 30); do
    if [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$n:443:127.0.0.1" "https://$n/" || true)" = 200 ] && [ "$(page "$n")" = "$(page ${DOMAIN})" ]; then ok=1; break; fi
    sleep 4
  done
  [ "$ok" = 1 ] || restore "https://$n does not answer with ${DOMAIN}'s page"
  echo "ok https://$n answers with the site's page itself"
done
# app.satellite.im as a visitor gets it, once Caddy has its certificate (waited for, two minutes at most): every header on
# the list on the page, on a 404 and on the worker, whose policy only the header can give it. Any missing, or no answer
# at all, puts the Caddyfile back.
if [ "$WITH_APP" = 1 ]; then
  WANT="$(mktemp)"
  printf '%s\\n' '${APP_WANTED.join('\n').replace(/'/g, "'\\''")}' > "$WANT"
  appcheck() {
    for p in / /argon2id.js /no-such-file-here.js; do
      h=$(curl -sS -D - -o /dev/null --max-time 10 --resolve "${APP_HOST}:443:127.0.0.1" "https://${APP_HOST}$p" | tr -d '\\r') || { echo "  $p: no answer"; return 1; }
      while IFS= read -r w; do printf '%s\\n' "$h" | grep -Fxiq -- "$w" || { echo "  $p lacks $w"; return 1; }; done < "$WANT"
      case "$p" in /no-such-file-here.js) ;; *) printf '%s\\n' "$h" | grep -Fxiq -- 'Cache-Control: ${HEADERS.cache.plain}' || { echo "  $p lacks Cache-Control: ${HEADERS.cache.plain}"; return 1; } ;; esac
    done
    # What the page asks for as it signs out or is removed: the browser told to clear everything it keeps for the app.
    h=$(curl -sS -D - -o /dev/null --max-time 10 -H 'Sec-Fetch-Site: same-origin' --resolve "${APP_HOST}:443:127.0.0.1" "https://${APP_HOST}/${CLEAR_PATH}" | tr -d '\\r') || { echo "  /${CLEAR_PATH}: no answer"; return 1; }
    printf '%s\\n' "$h" | grep -Fxiq -- '${CLEAR_WANTED}' || { echo "  /${CLEAR_PATH} lacks its Clear-Site-Data header"; return 1; }
    # And only to the page itself: asked from anywhere else (no Sec-Fetch-Site, another site's), it clears nothing.
    for from in '' 'Sec-Fetch-Site: cross-site'; do
      h=$(curl -sS -D - -o /dev/null --max-time 10 \${from:+-H "$from"} --resolve "${APP_HOST}:443:127.0.0.1" "https://${APP_HOST}/${CLEAR_PATH}" | tr -d '\\r') || { echo "  /${CLEAR_PATH}: no answer"; return 1; }
      if printf '%s\\n' "$h" | grep -iq '^clear-site-data:'; then echo "  /${CLEAR_PATH} clears for a request not from the page (\${from:-no Sec-Fetch-Site})"; return 1; fi
    done
  }
  ok=0
  for i in $(seq 1 30); do if appcheck >/dev/null 2>&1; then ok=1; break; fi; sleep 4; done
  if [ "$ok" = 1 ]; then echo "ok https://${APP_HOST} answers with every header on the list (/, a 404, /argon2id.js), and /${CLEAR_PATH} with its Clear-Site-Data header"; else appcheck || true; rm -f "$WANT"; restore "https://${APP_HOST} did not answer with every header on tool/web/headers.json's list, or /${CLEAR_PATH} without its Clear-Site-Data header"; fi
  rm -f "$WANT"
fi
echo "ok ${DOMAIN}'s blocks written and live"
`;

/** Every file under [dir], and their bytes. */
const measure = (dir) => {
  let files = 0, bytes = 0;
  const walk = (d) => {
    for (const e of readdirSync(d, { withFileTypes: true })) {
      if (e.isDirectory()) walk(join(d, e.name));
      else {
        files++;
        bytes += statSync(join(d, e.name)).size;
      }
    }
  };
  walk(dir);
  return { files, bytes };
};

console.log(`> Shipping ${DOMAIN}${withCaddy ? ' and its Caddy blocks' : ''} (one ssh session)`);
if (APP_BUILD) {
  const { files, bytes } = measure(APP_BUILD);
  console.log(`> and the app in a browser for ${APP_HOST}, from ${APP_BUILD} (${files} files, ${(bytes / 1048576).toFixed(1)} MB), into ${APP_DIR}`);
}
if (ADMIN_BUILD) {
  const { files, bytes } = measure(ADMIN_BUILD);
  console.log(`> and Uplink Admin in a browser for ${DOMAIN}/app/admin/, from ${ADMIN_BUILD} (${files} files, ${(bytes / 1048576).toFixed(1)} MB), into ${APP_DIR}/admin`);
}
if (printOnly) {
  process.stdout.write(REMOTE);
  process.exit(0);
}

const { BOX_ENV_KEYS, boxSshOptions, openBox, tarball } = await import('./lib/box.mjs');
const { loadEnv } = await import('./lib/box.mjs');
/** The site and the app in one tarball, under site/ and app/ (links to the two folders, followed by tar). */
const both = (siteDir) => {
  const stage = mkdtempSync(join(tmpdir(), 'ghost-site-'));
  try {
    symlinkSync(siteDir, join(stage, 'site'));
    if (APP_BUILD) symlinkSync(APP_BUILD, join(stage, 'app'));
    if (ADMIN_BUILD) symlinkSync(ADMIN_BUILD, join(stage, 'admin'));
    const tar = spawnSync('tar', ['-czhf', '-', '--no-xattrs', '--no-mac-metadata', '-C', stage, 'site', ...(APP_BUILD ? ['app'] : []), ...(ADMIN_BUILD ? ['admin'] : [])], { maxBuffer: 1024 * 1024 * 1024 });
    if (tar.status !== 0) fail(`tar failed: ${String(tar.stderr)}`);
    return tar.stdout;
  } finally {
    rmSync(stage, { recursive: true, force: true });
  }
};
if (existsSync(SITE_PRIVATE)) {
  cpSync(SITE_PRIVATE, SITE_DIR, { recursive: true });
  console.log(`+ ${SITE_PRIVATE} laid over the site: ${readdirSync(SITE_PRIVATE, { recursive: true }).filter((f) => statSync(join(SITE_PRIVATE, String(f))).isFile()).join(', ')}`);
} else {
  console.log(`! no ${SITE_PRIVATE}: the site ships without the hero's phone model, and draws its own plain phone there.`);
}
// What ships is a copy of the site made for readers that don't run its scripts (tool/lib/site_ship.mjs): the pages
// without their comments, and the home page with the versions out now written in. site/ itself is left as it is.
const { readFeeds, shipCopy } = await import('./lib/site_ship.mjs');
const shipped = shipCopy(SITE_DIR, await readFeeds());
console.log(`+ shipped as a copy: ${shipped.words}`);
let site;
try {
  site = SPLIT ? both(shipped.dir) : tarball(shipped.dir, 64 * 1024 * 1024);
} finally {
  rmSync(shipped.temp, { recursive: true, force: true });
}
const env = loadEnv(BOX_ENV_KEYS);
const box = openBox(env, boxSshOptions({ connectTimeout: 20, knownHosts: join(homedir(), '.ssh', 'known_hosts') }));
box.logIn();
const result = box.exec(REMOTE, { input: site, stdio: ['pipe', 'inherit', 'inherit'] });
if (!args.includes('--keep-connection')) box.close();
if (result.status !== 0) fail(result.status === 5 ? 'ssh refused the password: if .env is right, this is the box\'s lockout; wait it out.' : 'The remote step failed (output above).');

// From here, as a visitor would: the page, the version, and the download's headers.
const curl = (a) => spawnSync('curl', ['-s', '--max-time', '15', ...a], { encoding: 'utf8' });
const page = curl(['-o', '/dev/null', '-w', '%{http_code}', `https://${DOMAIN}/`]).stdout;
const info = curl(['-o', '/dev/null', '-w', '%{http_code}', `https://${DOMAIN}/apk.json`]).stdout;
const apk = curl(['-o', '/dev/null', '-w', '%{http_code}', '-r', '0-0', `https://${DOMAIN}/${APK}`]).stdout;
const links = curl(['-o', '/dev/null', '-w', '%{http_code} %{content_type}', `https://${DOMAIN}/.well-known/assetlinks.json`]).stdout;
console.log(`  https://${DOMAIN}/.well-known/assetlinks.json answers ${links || 'nothing yet'} (200 application/json once the block from --caddy is live)`);
const example = curl(['-o', '/dev/null', '-w', '%{http_code} %{content_type}', `https://${DOMAIN}/docs/examples/bills.uplinkplugin`]).stdout;
console.log(`  https://${DOMAIN}/docs/examples/bills.uplinkplugin answers ${example || 'nothing yet'} (200 application/json once the block from --caddy is live)`);
console.log(`  https://${DOMAIN}/ answers ${page || 'nothing yet'}; /apk.json ${info || 'nothing yet'}; /${APK} ${apk || 'nothing yet'} (404 for those two until the first tool/release.mjs)`);
if (page !== '200') console.log('  (a certificate can take a minute, or longer while the domain\'s DNS settles: Caddy keeps trying.)');
// The site's other names, from here as a visitor: the page itself (200), never sent on.
if (withCaddy) {
  for (const name of ALSO) {
    const got = curl(['-o', '/dev/null', '-w', '%{http_code} %{redirect_url}', `https://${name}/`]).stdout.trim();
    console.log(`  https://${name}/ answers ${got && !got.startsWith('000') ? got : 'nothing (its DNS record does not point at the box, or its certificate is still coming)'}`);
  }
}
if (ADMIN_BUILD) {
  // Uplink Admin as a visitor: its page and worker, under the app's headers.
  for (const path of ['/app/admin/', '/app/admin/argon2id.js']) {
    const got = curl(['-sS', '-D', '-', '-o', '/dev/null', `https://${DOMAIN}${path}`]);
    const lines = got.stdout.split(/\r?\n/).map((l) => l.toLowerCase());
    const missing = APP_WANTED.filter((w) => !lines.includes(w.toLowerCase()));
    console.log(`  https://${DOMAIN}${path}: ${!got.stdout ? 'answers nothing' : `${lines[0]}, ${missing.length ? `lacks ${missing.join(' | ')}` : 'every header on the list'}`}`);
  }
}
if (APP_BUILD || withCaddy) {
  // And from here, as a visitor: every header on the list, on the page, a 404 and the worker.
  for (const path of ['/', '/argon2id.js', '/no-such-file-here.js']) {
    const got = curl(['-sS', '-D', '-', '-o', '/dev/null', `https://${APP_HOST}${path}`]);
    const lines = got.stdout.split(/\r?\n/).map((l) => l.toLowerCase());
    const missing = APP_WANTED.filter((w) => !lines.includes(w.toLowerCase()));
    if (!got.stdout) console.log(`  https://${APP_HOST}${path} answers nothing yet (nothing until its DNS record points at the box and --caddy has run since)`);
    else console.log(`  https://${APP_HOST}${path}: ${missing.length ? `lacks ${missing.join(' | ')}` : 'every header on the list'}`);
  }
  const clear = curl(['-sS', '-D', '-', '-o', '/dev/null', '-H', 'Sec-Fetch-Site: same-origin', `https://${APP_HOST}/${CLEAR_PATH}`]).stdout;
  if (clear) console.log(`  https://${APP_HOST}/${CLEAR_PATH} from the page: ${clear.split(/\r?\n/).some((l) => l.toLowerCase() === CLEAR_WANTED.toLowerCase()) ? CLEAR_WANTED : `lacks ${CLEAR_WANTED}`}`);
  const elsewhere = curl(['-sS', '-D', '-', '-o', '/dev/null', '-H', 'Sec-Fetch-Site: cross-site', `https://${APP_HOST}/${CLEAR_PATH}`]).stdout;
  if (elsewhere) console.log(`  https://${APP_HOST}/${CLEAR_PATH} from another site: ${/^clear-site-data:/im.test(elsewhere) ? 'CLEARS (it must not)' : 'clears nothing'}`);
}
