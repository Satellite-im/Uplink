#!/usr/bin/env node
/**
 * Has the box send the header a page on another site needs to run the SDK's drop-in chat by its hash
 * (tool/lib/sdk_route.mjs says which and why).
 *
 *   node tool/deploy-sdk-route.mjs           adds the routes to the site's blocks on the box that lack them
 *   node tool/deploy-sdk-route.mjs --print   the script the box would run, and nothing sent
 *
 * Run after tool/deploy-site.mjs has put the pinned file there: it asks for that file at the end. The blocks on the box
 * hold routes tool/deploy-site.mjs's template doesn't, so they are not rewritten (no --caddy): this adds the routes just
 * before the last `handle` of every block that serves the site's folder, and changes no other line. Backed up, checked,
 * and put back if Caddy refuses it, or the site, its script or a release's file stops answering. Run again, it changes
 * nothing.
 */
import { existsSync, readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { sdkRoute } from './lib/sdk_route.mjs';

const SITE = '/opt/ghost-sms-site';
// The names whose blocks serve the site's folder (tool/deploy-site.mjs's DOMAIN and ALSO).
const ASKED = ['satellite.im', 'deepspaceshipping.co', 'uplinkmessenger.com'];
const printOnly = process.argv.includes('--print');
const fail = (message) => {
  console.error(`x ${message}`);
  process.exit(1);
};

// The file the docs' line names: what a page elsewhere is told to ask for.
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const pinned = /\/sdk\/(uplink-chat-[0-9A-Za-z.-]+-[0-9a-f]{12}\.js)"/.exec(readFileSync(join(ROOT, 'site', 'docs', 'sdk', 'web.md'), 'utf8'))?.[1];
if (!pinned || !existsSync(join(ROOT, 'site', 'sdk', pinned))) fail('The docs name no pinned file that is in site/sdk/: node tool/sdk-chat.mjs <uplink-sdk>/web/dist, then node tool/build-docs.mjs');

const REMOTE = String.raw`set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
CF=/etc/caddy/Caddyfile
ROUTE=$(mktemp); trap 'rm -f "$ROUTE"' EXIT
cat > "$ROUTE" <<'UPLINK_SDK_ROUTE'
${sdkRoute(SITE)}UPLINK_SDK_ROUTE
$SUDO test -f ${SITE}/sdk/${pinned} || { echo "x ${SITE}/sdk/${pinned} is not there: ship the site first. The Caddyfile is untouched"; exit 1; }
# A block is everything from a line at the margin that ends in { to a } at the margin. Its last handle, the one without a
# matcher, is where the routes go, and only where what it serves is the site's folder.
$SUDO awk -v route="$ROUTE" '
  function put(   l) { while ((getline l < route) > 0) print l; close(route) }
  /^[^ \t#}].*\{[ \t]*$/ { has = 0 }
  /^[ \t]*@sdkpinned / { has = 1 }
  held != "" { if ($0 ~ /^[ \t]*root \* ${SITE.replaceAll('/', '\\/')}[ \t]*$/ && !has) put(); print held; held = "" }
  /^\thandle \{[ \t]*$/ { held = $0; next }
  { print }
  END { if (held != "") print held }' "$CF" | $SUDO tee "$CF.next" >/dev/null
BLOCKS=$($SUDO grep -c '^[[:space:]]*@sdkpinned ' "$CF.next" || true)
[ "$BLOCKS" -ge 1 ] || { $SUDO rm -f "$CF.next"; echo "x no block serves the site's folder: the Caddyfile is untouched"; exit 1; }
if $SUDO cmp -s "$CF" "$CF.next"; then
  $SUDO rm -f "$CF.next"
  echo "ok the $BLOCKS blocks that serve the site have the SDK's routes already"
else
  # Lines may only have been added, and only whole routes.
  GONE=$($SUDO diff "$CF" "$CF.next" | grep -c '^<' || true)
  MORE=$($SUDO diff "$CF" "$CF.next" | grep -c '^>' || true)
  [ "$GONE" = 0 ] && [ $((MORE % $(grep -c '' "$ROUTE"))) = 0 ] || { $SUDO rm -f "$CF.next"; echo "x another line would change: the Caddyfile is untouched"; exit 1; }
  BACKUP="$CF.bak-$(date +%Y%m%d-%H%M%S)"
  $SUDO cp -a "$CF" "$BACKUP"
  restore() { echo "x $1: putting $BACKUP back"; $SUDO cp -a "$BACKUP" "$CF"; $SUDO systemctl reload caddy || true; exit 1; }
  $SUDO cp "$CF.next" "$CF"; $SUDO rm -f "$CF.next"
  $SUDO caddy validate --config "$CF" --adapter caddyfile >/dev/null 2>&1 || restore "caddy validate refused it"
  $SUDO systemctl reload caddy || restore "caddy would not reload"
  sleep 3
  ask() { curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$1:443:127.0.0.1" "https://$1$2"; }
  open() { curl -s -D - -o /dev/null --max-time 10 --resolve "$1:443:127.0.0.1" -H 'Origin: https://example.com' "https://$1$2" | tr -d '\r' | grep -qi '^access-control-allow-origin: \*$'; }
  for h in ${ASKED.join(' ')}; do
    [ "$(ask $h /)" = 200 ] || restore "$h no longer answers"
    [ "$(ask $h /mac.json)" = 200 ] || restore "$h no longer serves the release"
    for f in uplink-chat.js ${pinned}; do
      [ "$(ask $h /sdk/$f)" = 200 ] || restore "$h does not serve /sdk/$f"
      open $h /sdk/$f || restore "$h serves /sdk/$f without its header"
    done
    if open $h /; then restore "$h sends the header with its pages too"; fi
  done
  echo "ok the SDK's routes are in $BLOCKS blocks (backup $BACKUP)"
fi
`;

if (printOnly) {
  process.stdout.write(REMOTE);
  process.exit(0);
}

const { BOX_ENV_KEYS, boxSshOptions, loadEnv, openBox } = await import('./lib/box.mjs');
const box = openBox(loadEnv(BOX_ENV_KEYS), boxSshOptions({ connectTimeout: 20, knownHosts: join(homedir(), '.ssh', 'known_hosts') }));
console.log('> Logging in to the box');
box.logIn();
console.log("> Adding the SDK's routes to the site's blocks (one ssh session)");
const result = box.exec(REMOTE, { input: '', stdio: ['pipe', 'inherit', 'inherit'] });
box.close();
if (result.status !== 0) fail('The step on the box failed (output above).');
