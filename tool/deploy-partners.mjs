#!/usr/bin/env node
/**
 * Partnership requests from the site's Partners page, filed on a Notion board (Matt, 2026-12-11: "make the partnership
 * requests go to a new notion board").
 *
 *   node tool/deploy-partners.mjs           installs the service on the box, starts it, and asks Notion for the board
 *   node tool/deploy-partners.mjs --print   the script the box would run, and nothing sent
 *
 * The page (site/partners, site/pages.js) posts the form as JSON to /partners/send, which the site's Caddy blocks
 * pass to a small service on the box, 127.0.0.1:PORT: this script adds that one route to the blocks there, and
 * tool/deploy-site.mjs --caddy writes it with the rest. The service checks the
 * request, counts it against its limits (PER_ADDRESS an hour from one address, A_DAY in all), and makes a row on
 * "Uplink Partnership Requests" (BOARD) through Notion's API. Nothing is kept on the box but the journal's line of
 * "filed" or "refused", with no words of the request.
 *
 * The token is the relay's own ("Uplink feedback" integration, GHOST_NOTION_TOKEN in /etc/ghost-relay/env): the box
 * copies that one line into /etc/uplink-partners/env (root's alone), so it never leaves the box and is never printed.
 * The board must be shared with that integration (in Notion: the board's ... menu, Connections, "Uplink feedback"):
 * the last line this prints says whether Notion lets the integration see it.
 */
import { homedir } from 'node:os';
import { join } from 'node:path';

const BOARD = '4332ecf7f3ac8188b4b7ed8ec48ba8ec'; // "Uplink Partnership Requests"
const PORT = 18796; // tool/deploy-site.mjs's @partners block passes to it: the two must agree
// The names whose pages hold the form: each one's block on the box's Caddyfile gets the route.
const SITES = ['satellite.im', 'uplinkmessenger.com'];
const PER_ADDRESS = 5;
const A_DAY = 300;
const RELAY_ENV = '/etc/ghost-relay/env';
const ETC = '/etc/uplink-partners';
const BIN = '/usr/local/sbin/uplink-partners';
const printOnly = process.argv.includes('--print');
const fail = (message) => {
  console.error(`x ${message}`);
  process.exit(1);
};

const SERVICE = String.raw`#!/usr/bin/python3
# Partnership requests from the site's Partners page, filed on a Notion board (Uplink, tool/deploy-partners.mjs).
import json, os, re, sys, time, urllib.error, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TOKEN = os.environ['NOTION_TOKEN']
BOARD = '${BOARD}'
KINDS = ['Integrations', 'Communities and creators', 'Relay hosts and infrastructure', 'Press and research', 'Something else']
HEADERS = {'Authorization': 'Bearer ' + TOKEN, 'Notion-Version': '2022-06-28', 'Content-Type': 'application/json', 'User-Agent': 'uplink-partners'}
by_address, day = {}, [0, 0]

def notion(method, path, body=None):
    ask = urllib.request.Request('https://api.notion.com/v1' + path, data=json.dumps(body).encode() if body is not None else None, headers=HEADERS, method=method)
    try:
        with urllib.request.urlopen(ask, timeout=20) as answer:
            return answer.status
    except urllib.error.HTTPError as e:
        return e.code

def text(s):
    return [{'type': 'text', 'text': {'content': s[i:i + 1900]}} for i in range(0, len(s), 1900)] or []

def may(address):
    now = int(time.time())
    hour, today = now // 3600, now // 86400
    if day[0] != today:
        day[0], day[1] = today, 0
    had = by_address.get(address)
    n = had[1] if had and had[0] == hour else 0
    if n >= ${PER_ADDRESS} or day[1] >= ${A_DAY}:
        return False
    by_address[address] = (hour, n + 1)
    day[1] += 1
    if len(by_address) > 5000:
        for a in [a for a, v in by_address.items() if v[0] != hour]:
            del by_address[a]
    return True

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def answer(self, status, said):
        body = json.dumps({'ok': status == 200, 'said': said}).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'no-store')
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        if self.path != '/partners/send':
            return self.answer(404, 'no such address')
        try:
            size = int(self.headers.get('Content-Length') or 0)
        except ValueError:
            size = 0
        if size <= 0 or size > 16384:
            return self.answer(413, 'too long')
        try:
            got = json.loads(self.rfile.read(size))
            field = lambda name, most: str(got.get(name) or '').strip()[:most]
            name, org, email, kind, what = field('name', 120), field('org', 160), field('email', 200), field('kind', 60), field('what', 4000)
            trap = field('website', 200)
        except Exception:
            return self.answer(400, 'not a request')
        if trap:
            print('refused: a filled trap', flush=True)
            return self.answer(200, 'thank you')  # a robot hears what a person would
        if not name or not what or not re.match(r'^[^@\s]+@[^@\s]+\.[^@\s]+$', email):
            return self.answer(400, 'a name, an email address and a few words are needed')
        if kind not in KINDS:
            kind = 'Something else'
        address = (self.headers.get('X-Forwarded-For') or self.client_address[0]).split(',')[-1].strip()
        if not may(address):
            print('refused: over the limit', flush=True)
            return self.answer(429, 'too many requests')
        page = {'parent': {'database_id': BOARD}, 'properties': {
            'Request': {'title': text((org or name)[:160])},
            'Contact': {'rich_text': text(name)},
            'Email': {'email': email},
            'Company or project': {'rich_text': text(org)},
            'Kind': {'select': {'name': kind}},
            'Message': {'rich_text': text(what)},
            'Status': {'status': {'name': 'New'}},
        }}
        status = notion('POST', '/pages', page)
        if status != 200:
            print('failed: Notion answered %d' % status, flush=True)
            return self.answer(502, 'not filed')
        print('filed', flush=True)
        self.answer(200, 'thank you')

if len(sys.argv) > 1 and sys.argv[1] == '--check':
    status = notion('GET', '/databases/' + BOARD)
    print(status)
    sys.exit(0 if status == 200 else 1)
ThreadingHTTPServer(('127.0.0.1', ${PORT}), Handler).serve_forever()
`;

const REMOTE = String.raw`set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
command -v python3 >/dev/null || { echo "x this box has no python3, which the service is written in"; exit 1; }
$SUDO mkdir -p ${ETC}
$SUDO chmod 700 ${ETC}
# The integration's token: the relay's own line, copied on the box into a file only root reads. Never shown.
$SUDO sh -c 'umask 077; sed -n "s/^GHOST_NOTION_TOKEN=/NOTION_TOKEN=/p" ${RELAY_ENV} | head -1 > ${ETC}/env.next'
[ "$($SUDO grep -c '^NOTION_TOKEN=.\+' ${ETC}/env.next)" = 1 ] || { $SUDO rm -f ${ETC}/env.next; echo "x ${RELAY_ENV} has no GHOST_NOTION_TOKEN to use"; exit 1; }
$SUDO mv ${ETC}/env.next ${ETC}/env
$SUDO tee ${BIN} >/dev/null <<'EOF_SERVICE'
${SERVICE}EOF_SERVICE
$SUDO chmod 755 ${BIN}
$SUDO tee /etc/systemd/system/uplink-partners.service >/dev/null <<'EOF_UNIT'
[Unit]
Description=Partnership requests from the site, filed on a Notion board (Uplink, tool/deploy-partners.mjs)
Wants=network-online.target
After=network-online.target
[Service]
ExecStart=${BIN}
EnvironmentFile=${ETC}/env
DynamicUser=yes
Restart=on-failure
RestartSec=5
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
NoNewPrivileges=true
[Install]
WantedBy=multi-user.target
EOF_UNIT
$SUDO systemctl daemon-reload
$SUDO systemctl enable -q uplink-partners.service
$SUDO systemctl restart uplink-partners.service
sleep 2
echo "ok the service: $($SUDO systemctl is-active uplink-partners.service), on 127.0.0.1:${PORT}"
# An empty request, refused by the service itself: it is up and reads what it is sent.
echo "ok an empty request is answered $(curl -s -o /dev/null -w '%{http_code}' --max-time 10 -X POST -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:${PORT}/partners/send)"
# The address, in the site's blocks on the shared Caddyfile: only this one route is added, before the block's @relay
# line, where the block lacks it (tool/deploy-site.mjs --caddy writes the same route with the whole block; the blocks
# there now hold routes that script's template doesn't, so they are not rewritten here). Backed up, checked, and put
# back if Caddy refuses it or the site stops answering.
CF=/etc/caddy/Caddyfile
if [ "$($SUDO grep -c '@partners path /partners/send' "$CF")" -ge ${SITES.length} ]; then
  echo "ok the Caddyfile already passes /partners/send on"
else
  BACKUP="$CF.bak-$(date +%Y%m%d-%H%M%S)"
  $SUDO cp -a "$CF" "$BACKUP"
  $SUDO awk -v start='^(${SITES.map((n) => n.replace(/\./g, '[.]')).join('|')}) [{]' '
    $0 ~ start { inb = 1; has = 0 }
    inb && /@partners path/ { has = 1 }
    inb && /^\t@relay path / && !has {
      print "\t# Partnership requests from the Partners page (tool/deploy-partners.mjs): passed to its service on this box."
      print "\t@partners path /partners/send"
      print "\thandle @partners {"
      print "\t\trequest_body {"
      print "\t\t\tmax_size 32KB"
      print "\t\t}"
      print "\t\treverse_proxy 127.0.0.1:${PORT}"
      print "\t}"
      has = 1
    }
    /^}/ { inb = 0 }
    { print }' "$CF" | $SUDO tee "$CF.next" >/dev/null
  restore() { echo "x $1: putting $BACKUP back"; $SUDO cp -a "$BACKUP" "$CF"; $SUDO systemctl reload caddy || true; exit 1; }
  [ "$($SUDO grep -c '@partners path /partners/send' "$CF.next")" = ${SITES.length} ] || { $SUDO rm -f "$CF.next"; echo "x the site's blocks were not found as expected: the Caddyfile is untouched"; exit 1; }
  [ "$(( $($SUDO grep -c '' "$CF.next") - $($SUDO grep -c '' "$CF") ))" = ${SITES.length * 8} ] || { $SUDO rm -f "$CF.next"; echo "x the change is not the size it should be: the Caddyfile is untouched"; exit 1; }
  $SUDO cp "$CF.next" "$CF"; $SUDO rm -f "$CF.next"
  $SUDO caddy validate --config "$CF" --adapter caddyfile >/dev/null 2>&1 || restore "caddy validate refused it"
  $SUDO systemctl reload caddy || restore "caddy would not reload"
  sleep 3
  for h in ${SITES.join(' ')}; do
    [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$h:443:127.0.0.1" "https://$h/")" = 200 ] || restore "$h no longer answers"
    [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$h:443:127.0.0.1" -X POST -H 'Content-Type: application/json' -d '{}' "https://$h/partners/send")" = 400 ] || restore "$h does not pass /partners/send on"
  done
  echo "ok the Caddyfile passes /partners/send on for ${SITES.join(' and ')} (backup $BACKUP)"
fi
# Whether the integration may see the board.
SEEN=$($SUDO sh -c 'set -a; . ${ETC}/env; exec ${BIN} --check' 2>/dev/null || true)
[ -n "$SEEN" ] || SEEN=nothing
if [ "$SEEN" = 200 ]; then echo "ok Notion shows the board to the integration: requests will be filed"; else echo "! Notion answers $SEEN for the board: share it with the integration (the board's ... menu, Connections, Uplink feedback), then requests will be filed"; fi
`;

if (printOnly) {
  process.stdout.write(REMOTE);
  process.exit(0);
}

const { BOX_ENV_KEYS, boxSshOptions, loadEnv, openBox } = await import('./lib/box.mjs');
const box = openBox(loadEnv(BOX_ENV_KEYS), boxSshOptions({ connectTimeout: 20, knownHosts: join(homedir(), '.ssh', 'known_hosts') }));
console.log('> Logging in to the box');
box.logIn();
console.log('> Installing the partnership requests service (one ssh session)');
const result = box.exec(REMOTE, { input: '', stdio: ['pipe', 'inherit', 'inherit'] });
box.close();
if (result.status !== 0) fail('The step on the box failed (output above).');
