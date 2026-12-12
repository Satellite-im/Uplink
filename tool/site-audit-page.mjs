// Writes site/audit/index.html: the audits of 2026-12-11 for the people who use Uplink, as a timeline they can
// follow (Matt, 2026-12-12, of the PDF report: "its a LOT to read, help me get an "audit" page on the website that
// condenses this data down into readable chunks on a timeline so users can watch what was fixed").
//
//   node tool/site-audit-page.mjs
//
// The page's bar, footer and scripts are the Security page's as it stands (site/security/index.html), so run this
// again after the bar changes. What the page says is below: STEPS is the timeline, PARTS what was found and fixed
// in each part. Change a step's state (done, now, next) as the fixes go out, and run it again.
// The facts are those of the reports in UplinkMessenger/audits, as they stood on 2026-12-12.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const shell = readFileSync(join(ROOT, 'site/security/index.html'), 'utf8');

// The day 0.13.62 went out, in UTC as the page's other dates are (the evening of the 11th in New York).
const UPDATED = '12 December 2026';
const RELEASED = '12 Dec';
// The day of the site deploy that carries this page, the fixed web chat and Uplink Admin 0.1.1 together (UTC). If that
// deploy is on another day, change it and run this again before deploying.
const DEPLOYED = '12 Dec';

// state: done (finished), live (finished and with people now), now (under way), next (not started).
const STEPS = [
  ['11 Dec', 'done', 'The audit starts with the encryption',
    'The code that seals your messages was read line by line, and every suspected flaw had to be proven with a test before it was listed. No way was found to read a message, a file or a backup.',
    ['3 medium', '8 low']],
  ['11 Dec', 'done', 'Six more audits run side by side',
    'The relays, the core under the app, the developer kit, the browser extension, the bridges to other networks and the Monad contracts each got the same treatment.',
    ['7 audits', '129 findings']],
  ['11 Dec', 'done', 'Encryption fixes merged',
    'Each direction of a conversation gets its own key, and the app refuses a message it has already received. Both reached people with Uplink 0.13.62.',
    ['In 0.13.62']],
  ['11 Dec', 'live', 'Browser extension 0.2.6 on the site',
    'Your account key is sealed under a PIN, only the cookies a sign-in needs are sent, and weak password settings from a relay are refused. If you installed the extension earlier, download it again.',
    ['Live']],
  ['11 Dec', 'done', 'Developer kit: every message is signed',
    'The audit&rsquo;s one high-risk finding: in spaces built with the kit, a member could post under someone else&rsquo;s name. Messages, edits and deletes are now signed by their writer in all four languages.',
    ['In the code', 'Tests pass']],
  ['11 Dec', 'live', 'Bridge helpers rebuilt and published',
    'The helpers for WhatsApp, Signal, Discord, X, Slack and the rest were rebuilt on a current toolchain for Mac, Windows and Linux. The app only runs a helper that matches a fingerprint built into it.',
    ['Live']],
  ['11 Dec', 'done', 'Core fixes merged',
    'A relay you host from your own app can no longer be filled by one stranger, and fake packets can&rsquo;t shut a friend out. Both are in Uplink 0.13.62.',
    ['In 0.13.62']],
  ['12 Dec', 'done', 'Contracts fixed in the source, for mainnet',
    'Stardust, paid circles and usernames, with the safety delays closed up. The fixed contracts are in the source and were tried as a test set nobody uses. The testnet contracts people use today stay as they are, and nothing of real value rides on them. The fixes reach people when Uplink goes to the main network.',
    ['In the source', 'For mainnet']],
  ['12 Dec', 'live', 'All 20 relays run the fixes',
    'They carry fixes for all twenty medium findings, most of them ways a stranger could crowd other people out. The update went to one relay, then the main one, then the rest, and the live checks pass on every one.',
    ['Live']],
  [RELEASED, 'live', 'Uplink 0.13.62 is out',
    'The release that carries the encryption, core and bridge fixes to your device. Update to get them; a conversation is protected by the new keys once both people have.',
    ['Live']],
  [DEPLOYED, 'live', 'The fixed web chat and Uplink Admin 0.1.1 are live',
    'The web chat is built from the audited developer kit, so what people post through it is signed. Uplink Admin is built from Uplink 0.13.62&rsquo;s own code, and signs its automod rules and approvals in the same new form the web chat checks.',
    ['Live']],
  ['12 Dec', 'now', 'Every fix is checked a second time',
    'Each part is read again by a different AI reviewer from the one who fixed it, who tries to break the fixes. It has found some fixes that need more work and some new problems, high-risk ones among them. Those are being fixed now. We give the details and the new count once the fixes have reached everyone.',
    ['Under way']],
  ['After', 'next', 'Device approval, and the kit&rsquo;s packages',
    'A new sign-in by password will need a yes from a device you already use (extension 0.2.7). The developer kit&rsquo;s fixed packages are not published yet, and have no date.',
    ['Not started']],
  ['Then', 'next', 'Publish the reports',
    'The full technical reports go public once the fixes have reached everyone. An outside audit by people is still planned.',
    ['Not started']],
];

// Each part: name, where its fixes are, one line on what the audit found, then what was fixed (name, the change).
const PARTS = [
  ['Encryption', 'Live: 0.13.62', '3 medium, 8 low. Nobody could read your messages.', [
    ['Your own message could come back as your friend&rsquo;s', 'Fixed in part: each direction of a conversation has its own key. The rest comes in an app update.'],
    ['An old message could be delivered twice', 'The app remembers what it received for 40 days and refuses repeats.'],
    ['Recovery words sit inside your password-protected backup', 'Left as designed. The password lock has a higher floor; use a long password.'],
    ['Eight smaller things', 'Stricter reading of keys and signatures, a harder post-quantum key, automatic tests on every change.'],
  ]],
  ['Relays', 'Live', '20 medium, 30 low. No way to read or forge messages, take an account or create Stardust.', [
    ['A username could be taken from its owner', 'Two claims that cross can&rsquo;t both succeed; only the holder can give a name up.'],
    ['Anyone who knew your username could lock you out', 'Wrong guesses are counted by where they come from, with a growing wait.'],
    ['Verification texts could be used up', 'Sign-in codes have their own daily allowance.'],
    ['A stranger could stall or fill a relay (eleven findings)', 'Limits per place on rooms, connections, held mail, history and links; heavy checks are rationed and remembered.'],
    ['A relay could be made to run out of memory', 'Waiting messages and history are kept on disk, with limits that fit the machine.'],
    ['Circles and linked relays trusted too easily (four findings)', 'A relay believes only a circle&rsquo;s real owner and the relay it asked.'],
    ['The relay could overpay a network fee', 'It offers the middle price, never above a ceiling.'],
    ['Thirty smaller things', '24 are fixed, among them a bounty that could be paid twice and phone-number records now kept under a secret key. Three are fixed in part and three are left as they were.'],
  ]],
  ['Browser extension', 'Live: 0.2.6', '4 medium, 10 low.', [
    ['A relay could ask for a weak password lock', 'Any setting weaker than the app&rsquo;s own is refused.'],
    ['Your account key sat unlocked on disk', 'Sealed under a PIN asked at each browser start.'],
    ['The download on the site was an old build', 'The site offers 0.2.6. Download it again if yours is older.'],
    ['One password opened everything', 'Partly done: approval from a device you already use arrives with 0.2.7.'],
    ['Ten smaller things', 'Fewer cookies sent, tokens taken only from the real site, the popup names the account.'],
  ]],
  ['Bridges', 'Live: 0.13.62', '5 medium, 11 low.', [
    ['A link in an X message was fetched with your sign-in', 'Your sign-in goes only to X&rsquo;s own addresses.'],
    ['Sign-ins stayed on the relay after signing out', 'Fixed in part: signing out removes that network&rsquo;s sign-in from the sealed copy. Some cases are still being closed.'],
    ['The app could be pointed at the wrong helper', 'One place only, and each helper must match its fingerprint.'],
    ['Sign-ins were stored as plain files', 'Sealed with a key in your system&rsquo;s keychain.'],
    ['Helpers built with an out-of-date toolchain', 'Rebuilt on the current one; the scan comes back clean.'],
    ['Eleven smaller things', 'Signing out leaves nothing behind, crashes are contained, logs say less.'],
  ]],
  ['Developer kit', 'Web chat live', '1 high, 7 medium, 12 low.', [
    ['Anyone in a space could post as anyone else', 'Every message, edit, delete and kick is signed and checked.'],
    ['The relay was trusted for who wrote each message', 'Partly fixed: a signed message can&rsquo;t be changed. Unsigned ones are refused once the app signs too.'],
    ['An admin could freeze a space&rsquo;s member list or its moderation rules', 'Fixed in part: an admin can no longer lock the owner out for good. More is being done.'],
    ['An admin&rsquo;s permission worked in the owner&rsquo;s other spaces', 'Fixed in part: in spaces made with the kit, each permission names its space.'],
    ['A moderator&rsquo;s approval could be reused for other words', 'An approval covers the words themselves.'],
    ['Twelve smaller things', 'Length limits, links that can&rsquo;t hide where they go, an embed pinned to a fingerprinted file.'],
    ['Where it is', 'The web chat on the site is built from the fixed kit. Its packages for developers are not published yet.'],
  ]],
  ['Monad contracts', 'For mainnet', '3 medium, 9 low. Testnet only; nothing of real value rides on it.', [
    ['A safety delay on new Stardust could be skipped', 'Fixed in the source: the bridge&rsquo;s signer and limits wait the same seven days. The testnet contracts in use are not replaced, so this reaches people with mainnet.'],
    ['&ldquo;Verified on Monad&rdquo; was checked through the relay', 'The app reads usernames straight from Monad, from 0.13.62.'],
    ['Too much rested on single keys', 'The set-up scripts refuse it; the main network will use shared-control keys.'],
    ['Nine smaller things', 'The app&rsquo;s own are in 0.13.62: it checks the wallet it signs to. The contracts&rsquo; own (fee changes that wait seven days, proposals that expire) are fixed in the source, for mainnet.'],
  ]],
  ['Core', 'Live: 0.13.62', '1 medium, 5 low. Tor and the VPN held.', [
    ['One stranger could fill a relay you host', 'One address can hold 16 places at most.'],
    ['Fake packets could shut a friend out', 'Fixed.'],
    ['Three smaller things left for later', 'Among them: any program on your device can use the app&rsquo;s Tor connection.'],
  ]],
];

const OPEN = [
  ['The second check is not finished.', 'Some fixes need more work and new problems are being fixed, so more updates are coming. Keep Uplink up to date.'],
  ['Your password guards your backup.', 'Your recovery words are inside it, by design. Use a long one.'],
  ['Spaces are not fully signed yet.', 'The app has to sign its own messages before the protection is complete.'],
  ['The developer kit&rsquo;s fixed packages are not published yet.', 'The web chat on the site already uses the fixed kit.'],
  ['Device approval is not switched on.', 'Until it is, a password alone still signs the browser extension in.'],
  ['Both people need the update', 'before the new per-direction keys protect a conversation.'],
  ['The testnet contracts stay as they are.', 'Their fixes are in the source and go live with the main network, after an outside audit.'],
  ['No person outside Uplink has reviewed this yet.', 'These were audits by AI (Anthropic&rsquo;s Claude). We will publish what outside auditors find, too.'],
];

const WORD = { done: 'Done', live: 'Live', now: 'Under way', next: 'To come' };
const step = ([when, state, name, what, chips]) => `
      <li class="au-step is-${state}">
        <span class="au-when">${when}</span>
        <span class="au-dot" aria-hidden="true"></span>
        <div class="au-card">
          <p class="au-state">${WORD[state]}</p>
          <h3>${name}</h3>
          <p>${what}</p>
          <p class="au-chips">${chips.map((c) => `<span>${c}</span>`).join('')}</p>
        </div>
      </li>`;
const part = ([name, where, found, fixes], i) => `
      <details class="au-part" name="au-part"${i === 0 ? ' open' : ''}>
        <summary><b>${name}</b><span class="au-found">${found}</span><span class="au-where">${where}</span><svg class="u-i"><use href="#i-chev"/></svg></summary>
        <ul>${fixes.map(([n, f]) => `<li><b>${n}.</b> ${f}</li>`).join('')}</ul>
      </details>`;

const main = `<main>
<div class="pv-crumb"><div class="u-wrap"><span class="ek-num">04 <i>/</i> Security <i>/</i> Audit</span><span class="pv-crumb-pn"><a href="/security/">← Security</a><a href="/relays/">Relays →</a></span></div></div>
<style>
  /* The Audit page's own: a timeline down the left, and each part's fixes behind a fold. */
  .au-head { padding: clamp(2.6rem, 7vw, 5rem) 0 clamp(1.6rem, 4vw, 2.6rem); }
  .au-stats { display: grid; grid-template-columns: repeat(4, 1fr); max-width: 44rem; margin: 2.2rem auto 0; border-top: 1px solid var(--u-rule); border-bottom: 1px solid var(--u-rule); }
  .au-stats div { padding: 1rem .9rem .9rem; border-left: 1px solid var(--u-rule); text-align: left; }
  .au-stats div:first-child { border-left: 0; padding-left: 0; }
  .au-stats b { display: block; font: italic 900 clamp(1.5rem, 4.4vw, 2.1rem)/1 var(--u-display); color: rgb(var(--ac)); }
  .au-stats span { font: 500 .66rem/1.3 var(--u-mono); letter-spacing: .14em; text-transform: uppercase; color: var(--u-ink-3); }
  .au-short { max-width: 44rem; margin: 1.6rem auto 0; display: grid; gap: .6rem; text-align: left; padding: 0; list-style: none; }
  .au-short li { display: flex; gap: .7rem; align-items: flex-start; color: var(--u-ink-2); font-size: .98rem; line-height: 1.5; }
  .au-short .u-i { flex: none; width: 1.1rem; height: 1.1rem; margin-top: .2rem; color: rgb(var(--ac)); }
  .au-short b { color: var(--u-ink); }
  .au-sec { padding: clamp(1.6rem, 4vw, 2.8rem) 0; }
  .au-sec > .u-wrap { max-width: 52rem; }
  .au-sec h2 { font: italic 900 clamp(1.5rem, 3.6vw, 2.1rem)/1.05 var(--u-display); text-transform: uppercase; margin: 0 0 .5rem; }
  .au-sec .au-lede { color: var(--u-ink-2); margin: 0 0 1.8rem; max-width: 40rem; }
  .au-line { list-style: none; margin: 0; padding: 0; position: relative; }
  .au-line::before { content: ""; position: absolute; left: 5.35rem; top: .6rem; bottom: .6rem; width: 2px; background: var(--u-rule); }
  .au-step { display: grid; grid-template-columns: 4.2rem 2.3rem 1fr; align-items: start; padding: 0 0 1.1rem; position: relative; }
  .au-when { font: 500 .7rem/1.2 var(--u-mono); letter-spacing: .14em; text-transform: uppercase; color: var(--u-ink-3); padding-top: 1.15rem; text-align: right; }
  .au-dot { justify-self: center; margin-top: 1.05rem; width: .85rem; height: .85rem; border-radius: 50%; background: rgb(var(--ac)); box-shadow: 0 0 0 4px var(--u-bg); position: relative; z-index: 1; }
  .au-step.is-next .au-dot { background: var(--u-bg); border: 2px solid var(--u-ink-3); }
  .au-step.is-now .au-dot { background: var(--u-bg); border: 2px solid rgb(var(--ac)); box-shadow: 0 0 0 4px var(--u-bg), 0 0 0 7px rgba(var(--ac), .25); }
  .au-card { border: 1px solid var(--u-rule); border-radius: var(--u-r-lg); background: var(--u-paper); padding: 1rem 1.15rem 1rem; min-width: 0; }
  .au-step.is-now .au-card { border-color: rgba(var(--ac), .7); }
  .au-step.is-next .au-card { background: transparent; }
  .au-state { margin: 0 0 .35rem; font: 500 .66rem/1.2 var(--u-mono); letter-spacing: .16em; text-transform: uppercase; color: rgb(var(--ac)); }
  .au-step.is-next .au-state { color: var(--u-ink-3); }
  .au-card h3 { margin: 0 0 .35rem; font-size: 1.05rem; line-height: 1.3; }
  .au-card p { margin: 0; color: var(--u-ink-2); font-size: .95rem; line-height: 1.55; }
  .au-chips { display: flex; flex-wrap: wrap; gap: .4rem; margin-top: .7rem !important; }
  .au-chips span { font: 500 .66rem/1 var(--u-mono); letter-spacing: .1em; text-transform: uppercase; padding: .38rem .55rem; border-radius: 4px; color: rgb(var(--ac)); background: rgba(var(--ac), .12); }
  .au-step.is-next .au-chips span { color: var(--u-ink-3); background: var(--u-glow); }
  .au-part { border: 1px solid var(--u-rule); border-radius: var(--u-r-lg); background: var(--u-paper); margin: 0 0 .7rem; }
  .au-part summary { list-style: none; cursor: pointer; display: grid; grid-template-columns: 11rem 1fr auto 1.2rem; gap: .9rem; align-items: center; padding: 1rem 1.15rem; }
  .au-part summary::-webkit-details-marker { display: none; }
  .au-part summary b { font-size: 1.02rem; }
  .au-found { color: var(--u-ink-2); font-size: .92rem; line-height: 1.4; }
  .au-where { font: 500 .66rem/1 var(--u-mono); letter-spacing: .1em; text-transform: uppercase; padding: .38rem .55rem; border-radius: 4px; color: rgb(var(--ac)); background: rgba(var(--ac), .12); white-space: nowrap; }
  .au-part summary .u-i { width: 1.1rem; height: 1.1rem; color: var(--u-ink-3); transition: transform .15s; }
  .au-part[open] summary .u-i { transform: rotate(180deg); }
  .au-part ul { list-style: none; margin: 0; padding: 0 1.15rem .5rem; border-top: 1px solid var(--u-rule); }
  .au-part li { padding: .7rem 0; border-bottom: 1px solid var(--u-rule); color: var(--u-ink-2); font-size: .95rem; line-height: 1.5; }
  .au-part li:last-child { border-bottom: 0; }
  .au-part li b { color: var(--u-ink); }
  .au-open { list-style: none; margin: 0; padding: 0; display: grid; gap: .7rem; }
  .au-open li { padding: .9rem 1.15rem; border: 1px solid var(--u-rule); border-radius: var(--u-r-lg); color: var(--u-ink-2); font-size: .95rem; line-height: 1.5; }
  .au-open b { color: var(--u-ink); }
  .au-more { margin: 1.6rem 0 0; display: flex; flex-wrap: wrap; gap: .7rem; align-items: center; }
  .au-fine { margin: 1.2rem 0 0; font-size: .82rem; color: var(--u-ink-3); }
  @media (max-width: 640px) {
    .au-stats { grid-template-columns: repeat(2, 1fr); }
    .au-stats div:nth-child(3) { border-left: 0; padding-left: 0; }
    .au-stats div:nth-child(n+3) { border-top: 1px solid var(--u-rule); }
    .au-line::before { left: .4rem; }
    .au-step { grid-template-columns: 1.6rem 1fr; }
    .au-when { grid-column: 2; grid-row: 1; text-align: left; padding: 0 0 .4rem; }
    .au-dot { grid-column: 1; grid-row: 1 / span 2; justify-self: start; margin-top: .1rem; }
    .au-card { grid-column: 2; }
    .au-part summary { grid-template-columns: 1fr auto 1.2rem; }
    .au-found { grid-column: 1 / -1; grid-row: 2; }
  }
</style>
<section class="au-head" id="audit">
  <div class="u-wrap u-center">
    <span class="u-kicker">Security audit</span>
    <h2 class="u-h2">We went looking for <em>our own holes.</em></h2>
    <p class="u-sub">On 11 December 2026 we audited every part of Uplink. This page follows what was found and what has been fixed, and it changes as the fixes go out.</p>
    <div class="au-stats">
      <div><b>7</b><span>Parts audited</span></div>
      <div><b>129</b><span>Findings</span></div>
      <div><b>1</b><span>High risk</span></div>
      <div><b>43</b><span>Medium risk</span></div>
    </div>
    <ul class="au-short">
      <li><svg class="u-i"><use href="#i-check"/></svg><span><b>Nobody could read your messages.</b> No audit found a way for a relay or a stranger to read a message, a file or a backup.</span></li>
      <li><svg class="u-i"><use href="#i-check"/></svg><span><b>A second check is under way.</b> The first fixes are out. Checking them again has found some that need more work, and some new problems, high-risk ones among them. They are being fixed now, and the details follow once everyone has the fixes.</span></li>
      <li><svg class="u-i"><use href="#i-check"/></svg><span><b>The first fixes are out.</b> The relays run them, and the app&rsquo;s are in version 0.13.62: update to get them. The contract fixes wait for mainnet.</span></li>
    </ul>
  </div>
</section>

<section class="au-sec" id="timeline">
  <div class="u-wrap">
    <span class="ek-kicker">Timeline</span>
    <h2>What happened, in order.</h2>
    <p class="au-lede">A filled dot is finished. A ring is under way. An empty dot is still to come.</p>
    <ol class="au-line">${STEPS.map(step).join('')}
    </ol>
  </div>
</section>

<section class="au-sec" id="parts">
  <div class="u-wrap">
    <span class="ek-kicker">Part by part</span>
    <h2>What was found, and the fix.</h2>
    <p class="au-lede">Open a part to see each finding of the first audit in a line. The counts are that audit&rsquo;s; what the second check finds is added when it ends.</p>
    <div>${PARTS.map(part).join('')}
    </div>
  </div>
</section>

<section class="au-sec" id="open">
  <div class="u-wrap">
    <span class="ek-kicker">Still open</span>
    <h2>Where the gaps are.</h2>
    <p class="au-lede">A number of low-risk items are also left for later.</p>
    <ul class="au-open">${OPEN.map(([a, b]) => `<li><b>${a}</b> ${b}</li>`).join('')}</ul>
    <p class="au-more"><a class="u-btn u-btn--line u-btn--sm" href="https://github.com/UplinkMessenger" target="_blank" rel="noopener"><span>See the code</span></a></p>
    <p class="au-fine">Updated ${UPDATED}.</p>
  </div>
</section>
<script>
  // One part open at a time: opening one shuts the others (Matt, 2026-12-12: "when clicking one of the sections
  // collapse the others"). The name on each <details> does this by itself in newer browsers; this is for the rest.
  for (const d of document.querySelectorAll('.au-part')) d.addEventListener('toggle', () => {
    if (d.open) for (const o of document.querySelectorAll('.au-part[open]')) if (o !== d) o.open = false;
  });
</script>
`;

// The Security page's shell, with this page's name, words and colour in it.
const TITLE = 'Security audit · Uplink';
const DESC = 'Every part of Uplink was audited on 11 December 2026. What was found, in plain words, and a timeline of what has been fixed.';
let page = shell.slice(0, shell.indexOf('<main>')) + main + shell.slice(shell.indexOf('<section class="pv-cta">'));
const was = (re, to) => { if (!re.test(page)) throw new Error('not found in the Security page: ' + re); page = page.replace(re, to); };
was(/<title>[^<]*<\/title>/, `<title>${TITLE}</title>`);
was(/(<meta (?:name|property)="(?:og:|twitter:)?title" content=")[^"]*"/g, `$1${TITLE}"`);
was(/(<meta (?:name|property)="(?:og:|twitter:)?description" content=")[^"]*"/g, `$1${DESC}"`);
was(/https:\/\/uplinkmessenger\.com\/security\//g, 'https://uplinkmessenger.com/audit/');
was(/<body class="pv v12 pg-security" style="--ac:[^"]*">/, '<body class="pv v12 pg-audit" style="--ac:167,139,250">');
// This page is under Security in the menus; nothing in the bar is "the current page" but its own link.
was(/<a href="\/security\/" aria-current="page">/g, '<a href="/security/">');
was(/<a href="\/audit\/">/g, '<a href="/audit/" aria-current="page">');

mkdirSync(join(ROOT, 'site/audit'), { recursive: true });
writeFileSync(join(ROOT, 'site/audit/index.html'), page);
console.log('site/audit/index.html', page.length);
