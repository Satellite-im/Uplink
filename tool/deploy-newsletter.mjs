#!/usr/bin/env node
/**
 * The newsletter's real count on the site (Matt, 2026-12-11: "is it possible to tie into the emailoctopus api somehow
 * to show the real ... newsletter user signups", then "Yes, build it").
 *
 *   node tool/deploy-newsletter.mjs              installs the counter on the box and runs it once
 *   node tool/deploy-newsletter.mjs --list <id>  the same, for that list where the account has more than one
 *   node tool/deploy-newsletter.mjs --print      the script the box would run (the key left out), and nothing sent
 *
 * EmailOctopus's API key opens the whole account, so it never reaches a page: it lives on the box, in
 * /etc/uplink-newsletter/env (root's alone), and a timer there asks the API for the list every ten minutes and keeps only
 * the number of people subscribed, in /var/lib/uplink-newsletter/newsletter.json: {"subscribed": n, "at": "<time>"}.
 * The site serves that file as /newsletter.json: tool/deploy-site.mjs links it into each new copy of the site, and this
 * script into the one there now, so the shared Caddyfile is never touched. The newsletter card (site/news.js) shows the
 * number where the file answers, and nothing where it doesn't.
 *
 * The key is read from ~/.config/uplink/emailoctopus.key (or the file $UPLINK_EMAILOCTOPUS_KEY names), sent on ssh's
 * input and never on a command line, and never printed. The box is reached as tool/deploy-site.mjs reaches it
 * (tool/lib/box.mjs, one login).
 */
import { existsSync, readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';

const KEY_FILE = process.env.UPLINK_EMAILOCTOPUS_KEY || join(homedir(), '.config', 'uplink', 'emailoctopus.key');
const API = 'https://api.emailoctopus.com';
const ETC = '/etc/uplink-newsletter';
const DATA = '/var/lib/uplink-newsletter';
const BIN = '/usr/local/sbin/uplink-newsletter-count';
// tool/deploy-site.mjs's SITE, where the site is served from.
const SITE = '/opt/ghost-sms-site';
const args = process.argv.slice(2);
const printOnly = args.includes('--print');
const fail = (message) => {
  console.error(`x ${message}`);
  process.exit(1);
};
const flag = (name) => {
  const at = args.indexOf(`--${name}`);
  return at >= 0 ? args[at + 1] : null;
};

// What runs on the box every ten minutes: the list asked for, its subscribed count kept, the file swapped in whole.
// A failed ask leaves the last count where it is.
const COUNTER = String.raw`#!/usr/bin/python3
# The newsletter's count for the site (Uplink, tool/deploy-newsletter.mjs): EmailOctopus asked for the list's counts,
# and only the number subscribed kept, in ${DATA}/newsletter.json, which the site serves as /newsletter.json.
import datetime, json, os, tempfile, urllib.request
env = {}
for line in open('${ETC}/env'):
    if '=' in line:
        name, value = line.strip().split('=', 1)
        env[name] = value
ask = urllib.request.Request('${API}/lists/' + env['LIST'], headers={'Authorization': 'Bearer ' + env['KEY'], 'User-Agent': 'uplink-newsletter-count'})
with urllib.request.urlopen(ask, timeout=30) as answer:
    got = json.load(answer)
counts = got['counts']
if isinstance(counts, list):
    counts = counts[0]
n = int(counts['subscribed'])
out = json.dumps({'subscribed': n, 'at': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')})
fd, path = tempfile.mkstemp(dir='${DATA}', prefix='.next-')
with os.fdopen(fd, 'w') as f:
    f.write(out + '\n')
os.chmod(path, 0o644)
os.replace(path, '${DATA}/newsletter.json')
print(out)
`;

// Run on the box. Its input is the env file's two lines (the key and the list); nothing else of it is written anywhere.
const REMOTE = String.raw`set -e
SUDO=; [ "$(id -u)" -eq 0 ] || SUDO=sudo
command -v python3 >/dev/null || { echo "x this box has no python3, which the counter is written in"; exit 1; }
$SUDO mkdir -p ${ETC} ${DATA}
$SUDO chmod 700 ${ETC}
$SUDO chmod 755 ${DATA}
# The key and the list, from this script's input, into a file only root reads.
$SUDO sh -c 'umask 077; cat > ${ETC}/env.next'
[ "$($SUDO grep -c '^KEY=.\+' ${ETC}/env.next)" = 1 ] && [ "$($SUDO grep -c '^LIST=.\+' ${ETC}/env.next)" = 1 ] || { $SUDO rm -f ${ETC}/env.next; echo "x the key and list did not arrive"; exit 1; }
$SUDO mv ${ETC}/env.next ${ETC}/env
$SUDO tee ${BIN} >/dev/null <<'EOF_COUNTER'
${COUNTER}EOF_COUNTER
$SUDO chmod 755 ${BIN}
$SUDO tee /etc/systemd/system/uplink-newsletter.service >/dev/null <<'EOF_UNIT'
[Unit]
Description=The newsletter's count for the site (Uplink, tool/deploy-newsletter.mjs)
Wants=network-online.target
After=network-online.target
[Service]
Type=oneshot
ExecStart=${BIN}
ProtectSystem=strict
ReadWritePaths=${DATA}
PrivateTmp=true
NoNewPrivileges=true
EOF_UNIT
$SUDO tee /etc/systemd/system/uplink-newsletter.timer >/dev/null <<'EOF_UNIT'
[Unit]
Description=The newsletter's count for the site, every ten minutes
[Timer]
OnBootSec=1min
OnUnitActiveSec=10min
[Install]
WantedBy=timers.target
EOF_UNIT
$SUDO systemctl daemon-reload
$SUDO systemctl start uplink-newsletter.service || { echo "x the first count failed:"; $SUDO journalctl -u uplink-newsletter -n 20 --no-pager | grep -v KEY; exit 1; }
$SUDO systemctl enable -q --now uplink-newsletter.timer
echo "ok counted: $(cat ${DATA}/newsletter.json)"
# Into the site there now (tool/deploy-site.mjs does it for each new copy).
$SUDO ln -sfn ${DATA}/newsletter.json ${SITE}/newsletter.json
echo "ok ${SITE}/newsletter.json links to it; the timer: $($SUDO systemctl is-active uplink-newsletter.timer)"
`;

if (printOnly) {
  process.stdout.write(REMOTE);
  process.exit(0);
}

if (!existsSync(KEY_FILE)) fail(`No ${KEY_FILE}: put EmailOctopus's API key there (the key alone). Nothing was sent.`);
const key = readFileSync(KEY_FILE, 'utf8').trim();
if (!key || /\s/.test(key)) fail(`${KEY_FILE} should hold the key alone, on one line. Nothing was sent.`);

// The list: the one given, or the account's only one.
const lists = await fetch(`${API}/lists?limit=100`, { headers: { Authorization: `Bearer ${key}` } });
if (!lists.ok) fail(`EmailOctopus answered ${lists.status} for the account's lists: is the key right? Nothing was sent.`);
const all = (await lists.json()).data || [];
const subscribed = (l) => (Array.isArray(l.counts) ? l.counts[0] : l.counts)?.subscribed;
let list = flag('list');
if (list && !all.some((l) => l.id === list)) fail(`The account has no list ${list}. Nothing was sent.`);
if (!list) {
  if (all.length !== 1) {
    for (const l of all) console.log(`  ${l.id}  ${l.name}  (${subscribed(l)} subscribed)`);
    fail(`The account has ${all.length} lists: say which with --list <id>. Nothing was sent.`);
  }
  list = all[0].id;
}
const chosen = all.find((l) => l.id === list);
console.log(`> The list: ${chosen.name} (${list}), ${subscribed(chosen)} subscribed`);

const { BOX_ENV_KEYS, boxSshOptions, loadEnv, openBox } = await import('./lib/box.mjs');
const box = openBox(loadEnv(BOX_ENV_KEYS), boxSshOptions({ connectTimeout: 20, knownHosts: join(homedir(), '.ssh', 'known_hosts') }));
console.log('> Logging in to the box');
box.logIn();
console.log('> Installing the newsletter counter (one ssh session)');
const result = box.exec(REMOTE, { input: `KEY=${key}\nLIST=${list}\n`, stdio: ['pipe', 'inherit', 'inherit'] });
if (!args.includes('--keep-connection')) box.close();
if (result.status !== 0) fail('The step on the box failed (output above).');

const live = await fetch(`https://satellite.im/newsletter.json?n=${Date.now()}`).then((r) => (r.ok ? r.text() : `${r.status}`)).catch((e) => e.message);
console.log(`ok live: https://satellite.im/newsletter.json says ${live.trim()}`);
