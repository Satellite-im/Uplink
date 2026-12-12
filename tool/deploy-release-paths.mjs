#!/usr/bin/env node
/**
 * Has the box serve what a release now has beside the app: the helpers of the other networks, fetched by a copy of
 * the app when a network is first switched on (tool/release-helpers.mjs; /helpers/<name>/<sha256>/<file>), and the
 * Mac's two downloads (tool/release-mac.mjs --thin). Matt, 2026-12-11: "merge it into main and publish the helpers".
 *
 *   node tool/deploy-release-paths.mjs           adds the paths to the blocks on the box that lack them
 *   node tool/deploy-release-paths.mjs --print   the script the box would run, and nothing sent
 *
 * The release's files are served by one line in each of the app's blocks on the box's Caddyfile, `@release path ...`,
 * from /opt/ghost-sms-release. tool/deploy-site.mjs --caddy writes that line with the whole block (RELEASED), but the
 * blocks there hold routes that script's template doesn't, so they are not rewritten here: this adds the paths below
 * to the end of that one line, in every block whose line serves /mac.json, and to nothing else. Backed up, checked,
 * and put back if Caddy refuses it, or the site or a release file stops answering. Run again, it changes nothing.
 */
import { homedir } from 'node:os';
import { join } from 'node:path';

// As tool/deploy-site.mjs names them (HELPERS, MAC_THIN): the two must agree.
const PATHS = ['/helpers/*', '/ghost-messaging-mac-arm64.zip', '/ghost-messaging-mac-arm64.dmg', '/ghost-messaging-mac-x64.zip', '/ghost-messaging-mac-x64.dmg'];
const RELEASE = '/opt/ghost-sms-release';
// Asked on the box itself after the change, by name: the page, a release file, and a file under /helpers/. The site's
// name, and the backend's, which is where a copy of the app asks for a helper (lib/site.dart's backendUrl).
const ASKED = ['satellite.im', 'deepspaceshipping.co'];
const printOnly = process.argv.includes('--print');
const fail = (message) => {
  console.error(`x ${message}`);
  process.exit(1);
};

const REMOTE = String.raw`set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
CF=/etc/caddy/Caddyfile
# The helpers' folder, and a line in it to ask for: a file there is named by its own SHA-256 and never changed.
$SUDO mkdir -p ${RELEASE}/helpers
$SUDO chmod 755 ${RELEASE} ${RELEASE}/helpers
echo "Uplink's helpers for other networks, each in a folder named by its SHA-256 (tool/release-helpers.mjs)." | $SUDO tee ${RELEASE}/helpers/README.txt >/dev/null
$SUDO chmod 644 ${RELEASE}/helpers/README.txt
$SUDO awk -v add='${PATHS.join(' ')}' '
  /^[ \t]*@release path / && / \/mac[.]json( |$)/ {
    n = split(add, want, " "); line = $0; sub(/[ \t]+$/, "", line)
    for (i = 1; i <= n; i++) if (index(" " line " ", " " want[i] " ") == 0) line = line " " want[i]
    print line; next
  }
  { print }' "$CF" | $SUDO tee "$CF.next" >/dev/null
LINES=$($SUDO grep -c '^[[:space:]]*@release path.* /mac[.]json' "$CF" || true)
[ "$LINES" -ge 1 ] || { $SUDO rm -f "$CF.next"; echo "x no block serves /mac.json: the Caddyfile is untouched"; exit 1; }
if $SUDO cmp -s "$CF" "$CF.next"; then
  $SUDO rm -f "$CF.next"
  echo "ok the $LINES blocks that serve the release already serve ${PATHS.join(' ')}"
else
  # Only those lines may differ, and each only by what was added to its end.
  CHANGED=$($SUDO diff "$CF" "$CF.next" | grep -c '^>' || true)
  [ "$CHANGED" -le "$LINES" ] && [ "$($SUDO grep -c '' "$CF.next")" = "$($SUDO grep -c '' "$CF")" ] || { $SUDO rm -f "$CF.next"; echo "x the change is not the size it should be: the Caddyfile is untouched"; exit 1; }
  [ "$($SUDO diff "$CF" "$CF.next" | grep '^>' | grep -vc '@release path ' || true)" = 0 ] || { $SUDO rm -f "$CF.next"; echo "x another line would change: the Caddyfile is untouched"; exit 1; }
  BACKUP="$CF.bak-$(date +%Y%m%d-%H%M%S)"
  $SUDO cp -a "$CF" "$BACKUP"
  restore() { echo "x $1: putting $BACKUP back"; $SUDO cp -a "$BACKUP" "$CF"; $SUDO systemctl reload caddy || true; exit 1; }
  $SUDO cp "$CF.next" "$CF"; $SUDO rm -f "$CF.next"
  $SUDO caddy validate --config "$CF" --adapter caddyfile >/dev/null 2>&1 || restore "caddy validate refused it"
  $SUDO systemctl reload caddy || restore "caddy would not reload"
  sleep 3
  ask() { curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$1:443:127.0.0.1" "https://$1$2"; }
  for h in ${ASKED.join(' ')}; do
    [ "$(ask $h /)" = 200 ] || restore "$h no longer answers"
    [ "$(ask $h /mac.json)" = 200 ] || restore "$h no longer serves the release"
    [ "$(ask $h /helpers/README.txt)" = 200 ] || restore "$h does not serve /helpers/"
  done
  echo "ok $CHANGED of the $LINES blocks that serve the release now serve ${PATHS.join(' ')} (backup $BACKUP)"
fi
for h in ${ASKED.join(' ')}; do
  echo "ok $h/helpers/README.txt answers $(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$h:443:127.0.0.1" "https://$h/helpers/README.txt")"
done
`;

if (printOnly) {
  process.stdout.write(REMOTE);
  process.exit(0);
}

const { BOX_ENV_KEYS, boxSshOptions, loadEnv, openBox } = await import('./lib/box.mjs');
const box = openBox(loadEnv(BOX_ENV_KEYS), boxSshOptions({ connectTimeout: 20, knownHosts: join(homedir(), '.ssh', 'known_hosts') }));
console.log('> Logging in to the box');
box.logIn();
console.log('> Adding the release\'s new paths to the blocks that serve it (one ssh session)');
const result = box.exec(REMOTE, { input: '', stdio: ['pipe', 'inherit', 'inherit'] });
box.close();
if (result.status !== 0) fail('The step on the box failed (output above).');
