// Writes index.html (pictures from img/, with the notes) and emailoctopus.html (pictures at their hosted addresses,
// notes taken out) for the DeltaV email, plus subject.txt, preview-text.txt and plain.txt.
//
//   node email/2026-12-supernova/build.cjs
//
// The pictures go live at https://satellite.im/email/2026-12-supernova/ once img/ is copied to
// site/email/2026-12-supernova/ and the site is deployed.
const fs = require('fs');
const path = require('path');
const DIR = __dirname;
const HOSTED = 'https://satellite.im/email/2026-12-supernova/';

const DELTAV = 'https://deltav.monad.xyz/startup/uplink';
const POST = 'https://x.com/UplinkMessenger/status/2131412163218551216';
const STORY = 'https://medium.com/uplink-messenger/operation-supernova-ff1693208817';
const SITE = 'https://uplinkmessenger.com/';

const SUBJECT = 'Uplink is on DeltaV. Do you believe in it?';
const PREVIEW = 'We’re listed on DeltaV by Monad. Follow us and press Believe: it’s the clearest way to show Uplink is worth betting on.';

const MONO = "font-family:ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;";
const SAIRA = "font-family:'Saira', 'Arial Black', 'Helvetica Neue', Arial, sans-serif; font-style:italic; font-weight:900;";
const SANS = "font-family:-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif;";
// The DeltaV picture's violet: the words' accent, and the button's ground.
const VIOLET = '#a78bfa';
const DEEP = '#7c5cf5';

const kicker = (text) => `<p style="margin:0; ${MONO} font-size:12px; line-height:16px; letter-spacing:.14em; text-transform:uppercase; color:${VIOLET};">${text}</p>`;
const h2 = (a, b, mb = 14) => `<h2 class="h2" style="margin:0 0 ${mb}px; ${SAIRA} font-size:30px; line-height:1.02; letter-spacing:-.01em; text-transform:uppercase; color:#ffffff;">${a}<br><span style="color:${VIOLET};">${b}</span></h2>`;
const lede = (text, mb = 20) => `<p style="margin:0 0 ${mb}px; ${SANS} font-size:16px; line-height:1.6; color:#c6c6cb;">${text}</p>`;
const check = (text, last) => `<p style="margin:0 0 ${last ? 0 : 9}px; ${SANS} font-size:14px; line-height:1.5; color:#e9e9ec;"><img src="img/small-check.png" width="16" height="16" alt="" style="display:inline-block; vertical-align:-3px; margin-right:8px; border:0;">${text}</p>`;
const checks = (list) => `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="border-top:1px solid #2a2a31;"><tr><td style="padding:16px 0 0;">
          ${list.map((t, i) => check(t, i === list.length - 1)).join('\n          ')}
        </td></tr></table>`;
const more = (href, text) => `<p style="margin:22px 0 0; ${SANS} font-size:15px; line-height:1.4;"><a href="${href}" style="color:#ffffff; font-weight:700; text-decoration:underline; text-decoration-color:${VIOLET}; text-underline-offset:4px;">${text}</a><span style="color:${VIOLET};">&nbsp;&rarr;</span></p>`;
const card = (inner, border = '#2a2a31') => `
  <tr><td class="gutter" style="padding:0 16px 20px;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#0d0b14" style="background:#0d0b14; border:1px solid ${border}; border-radius:14px; border-collapse:separate;">${inner}
    </table>
  </td></tr>`;
// One step or plan: the kit's icon as a violet badge, a name, a short tag, and a line on it.
const way = ([badge, name, tag, how], last) => `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 ${last ? 0 : 18}px;"><tr>
          <td width="62" valign="top" style="width:62px; padding-top:1px;"><img src="img/badge-${badge}.png" width="52" height="46" alt="" style="display:block; border:0;"></td>
          <td valign="top">
            <p style="margin:0 0 3px; ${SANS} font-size:15px; line-height:1.4; font-weight:700; color:#ffffff;">${name}</p>
            ${tag ? `<p style="margin:0 0 5px; ${MONO} font-size:11px; line-height:15px; letter-spacing:.1em; text-transform:uppercase; color:${VIOLET};">${tag}</p>` : ''}
            <p style="margin:0; ${SANS} font-size:14px; line-height:1.55; color:#c6c6cb;">${how}</p>
          </td>
        </tr></table>`;
const ways = (list) => list.map((w, i) => way(w, i === list.length - 1)).join('\n        ');
const button = (href, text, solid) => `<td class="btn-col btn-mid" valign="top" style="padding:0 6px;">
            <table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr>
              <td class="btn"${solid ? ` bgcolor="${DEEP}"` : ''} style="${solid ? `background:${DEEP}; border:1px solid ${DEEP};` : 'border:1px solid #55555c;'} border-radius:5px;">
                <a href="${href}" style="display:inline-block; padding:13px 24px; ${SAIRA} font-size:16px; line-height:20px; letter-spacing:.03em; text-transform:uppercase; color:#ffffff; text-decoration:none;">${text}</a>
              </td>
            </tr></table>
          </td>`;
const buttons = (a, b) => `<table role="presentation" cellpadding="0" cellspacing="0" border="0" align="center" style="margin:0 auto;"><tr>
          ${button(...a, true)}
          ${button(...b, false)}
        </tr></table>`;

// From DeltaV's page: "Follow Uplink, become a believer, read weekly updates from the founders, and send community feedback".
const BACK = [
  ['bell', 'Follow Uplink on DeltaV', 'Step 1', 'Open Uplink&rsquo;s page on DeltaV, sign in, and press Follow.'],
  ['sparkles', 'Press Believe', 'Step 2', 'Become a believer. You&rsquo;ll get our weekly updates from the founders, and you can send us feedback right there.'],
  ['repeat', 'Repost the announcement', 'Step 3', 'Share our post on X so the people you know hear about Uplink. Marketing is the thing we never did well in 2022, and you can help fix that.'],
];
// From the article's "Where we hope to go". The raise's terms are left to the article.
const NEXT = [
  ['users', 'A team for every part', '', 'Seven engineers, one each for the app, the Rust core, the cryptography, voice and video, the relays, bridges and the extension, and the SDK. Today almost all of that is one person.'],
  ['shield-check', 'A real security audit', '', 'Outside reviewers go through the cryptography and the Monad contracts before anything of value rides on Uplink. We&rsquo;ll publish what they find.'],
  ['rocket', 'Stardust on mainnet', '', 'We&rsquo;re aiming to launch the token between November 2027 and January 2028, and we&rsquo;ll carry every testnet balance across.'],
  ['code', 'The SDK, everywhere', '', 'Releases on npm, crates.io and pub.dev, and UI kits for Flutter, React Native, iOS and Android.'],
];
const BELIEVE = [
  '<b style="color:#ffffff;">What you say is yours.</b> Sealed on your device, opened only on your friend&rsquo;s.',
  '<b style="color:#ffffff;">No account, no phone number.</b> Start talking without handing over who you are.',
  '<b style="color:#ffffff;">Full quality, not good enough.</b> 510 kb/s stereo voice, 4K video, files sent whole.',
  '<b style="color:#ffffff;">Open, all of it.</b> Every Uplink repository is MIT-licensed.',
  '<b style="color:#ffffff;">A chain only where it removes trust.</b> Nothing about you goes on chain.',
  '<b style="color:#ffffff;">Say where the gaps are.</b> If something is unfinished or on a test network, we say so.',
];
const STORY_FACTS = [
  'Rebuilt almost alone: 228 of Uplink&rsquo;s 244 commits',
  '700+ people signed up, with no paid marketing',
  'Live on Mac, Windows, Linux, Android and the web',
  'On Monad, where giving 10,000 people a token costs about $2',
];
const STATS = [['700+', 'Signed up'], ['49', 'Releases in 2 weeks'], ['$0', 'On marketing']];

const NOTES = `<!--
  Uplink's DeltaV email, December 2026 (Matt, 2026-12-11: "put together an email for email octopus styled like our recent
  tweets X pushing people to https://deltav.monad.xyz/startup/uplink link to the x post we put as well and encourage people
  to support us and believe in us on the project", "also link our latest medium post", "use some of the verbage and
  direction from that article in the email").

  Subject:    ${SUBJECT}
  Preheader:  ${PREVIEW}

  Styled as the DeltaV post on X (${POST}): its picture first, its violet, the site's Saira headings. The pictures (img/)
  are drawn by draw.cjs: the post's own picture, and the app's icon kit as violet badges. None is generated artwork.

  The words and figures are from Operation: Supernova (${STORY}), whose raise terms are left to the article,
  and DeltaV's page ("Follow Uplink, become a believer, read weekly updates from the founders, and send community feedback").

  Before sending:
  - Copy img/ to site/email/2026-12-supernova/ and deploy the site, or the pictures don't load.
  - emailoctopus.html is this with the pictures at their full addresses and the notes taken out.
  - {{UnsubscribeURL}} and {{SenderInfo}} are EmailOctopus's merge tags.
-->`;

const html = `<!doctype html>
<html lang="en" xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="x-apple-disable-message-reformatting">
<meta name="format-detection" content="telephone=no, date=no, address=no, email=no">
<meta name="color-scheme" content="dark">
<meta name="supported-color-schemes" content="dark">
<title>${SUBJECT}</title>
@@NOTES@@
<!--[if mso]>
<xml><o:OfficeDocumentSettings><o:AllowPNG/><o:PixelsPerInch>96</o:PixelsPerInch></o:OfficeDocumentSettings></xml>
<style>h1, h2, h3, p, a, td { font-family: Arial, sans-serif !important; }</style>
<![endif]-->
<link href="https://fonts.googleapis.com/css2?family=Saira:ital,wght@1,800;1,900&display=swap" rel="stylesheet">
<style>
  html, body { margin: 0 !important; padding: 0 !important; width: 100% !important; background: #040406; }
  body { -webkit-text-size-adjust: 100%; -ms-text-size-adjust: 100%; }
  table { border-spacing: 0; mso-table-lspace: 0; mso-table-rspace: 0; }
  td { padding: 0; }
  img { border: 0; outline: none; text-decoration: none; -ms-interpolation-mode: bicubic; }
  a { text-decoration: none; }
  a[x-apple-data-detectors] { color: inherit !important; text-decoration: none !important; }
  /* The site's forward lean on buttons, where the mail app can draw it. */
  .btn { transform: skewX(-10deg); }
  .btn a { transform: skewX(10deg); }

  @media only screen and (max-width: 620px) {
    .gutter { padding-left: 12px !important; padding-right: 12px !important; }
    .pad { padding-left: 20px !important; padding-right: 20px !important; }
    .h1 { font-size: 33px !important; }
    .h2 { font-size: 25px !important; }
    .stat { font-size: 24px !important; }
    .btn-col { display: block !important; width: 100% !important; padding: 0 0 12px !important; }
    .btn-mid table { margin: 0 auto !important; }
    .br-d { display: none !important; }
  }
</style>
</head>
<body style="margin:0; padding:0; background:#040406;">

<div style="display:none; max-height:0; max-width:0; overflow:hidden; opacity:0; color:transparent; font-size:1px; line-height:1px; mso-hide:all;">
  ${PREVIEW}
  &#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;
</div>

<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#040406" style="background:#040406;">
<tr><td align="center" style="padding:0 0 44px;">

<!--[if mso]><table role="presentation" width="600" align="center" cellpadding="0" cellspacing="0" border="0"><tr><td><![endif]-->
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:600px; margin:0 auto;">

  <tr><td class="gutter" style="padding:26px 16px 14px;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
      <td align="left" valign="middle">
        <a href="${SITE}" style="text-decoration:none;">
          <img src="img/logo.png" width="84" height="64" alt="Uplink" style="display:block; width:84px; height:auto; border:0;">
        </a>
      </td>
      <td align="right" valign="middle" style="${MONO} font-size:11px; line-height:16px; letter-spacing:.14em; text-transform:uppercase; color:#8a8a8f;">
        Operation: Supernova
      </td>
    </tr></table>
  </td></tr>

  <tr><td class="gutter" style="padding:0 16px 6px;">
    <a href="${POST}" style="text-decoration:none;">
      <img src="img/hero.jpg" width="568" alt="Uplink has reached DeltaV. Now listed on DeltaV by Monad: private text, voice and video, sealed end to end and fully open source, with Stardust and usernames on Monad." style="display:block; width:100%; max-width:568px; height:auto; border:0; border-radius:12px;">
    </a>
  </td></tr>

  <tr><td class="gutter pad" style="padding:30px 28px 26px;">
    <table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr><td width="40" height="3" bgcolor="${VIOLET}" style="width:40px; height:3px; line-height:3px; font-size:0; background:${VIOLET};">&nbsp;</td></tr></table>
    <div style="height:18px; line-height:18px; font-size:0;">&nbsp;</div>
    ${kicker('Now listed on DeltaV by Monad')}
    <div style="height:12px; line-height:12px; font-size:0;">&nbsp;</div>
    <h1 class="h1" style="margin:0 0 14px; ${SAIRA} font-size:40px; line-height:1.0; letter-spacing:-.01em; text-transform:uppercase; color:#ffffff;">Believe in<br><span style="color:${VIOLET};">what forms next.</span></h1>
    ${lede('Uplink is now listed on DeltaV, Monad&rsquo;s home for the startups building on it. It&rsquo;s where people follow a project, say they believe in it, and hear from its founders every week. If you&rsquo;ve used Uplink, or you just want a messenger nobody in the middle can read, this is the moment to say so.', 24)}
    ${buttons([DELTAV, 'Believe in Uplink'], [POST, 'See the post on X'])}
    <div style="height:26px; line-height:26px; font-size:0;">&nbsp;</div>
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="border-top:1px solid #2a2a31; border-bottom:1px solid #2a2a31;"><tr>
      ${STATS.map(([n, l], i) => `<td width="33%" valign="top" style="width:33%; padding:16px 0 14px ${i ? 14 : 0}px;${i ? ' border-left:1px solid #2a2a31;' : ''}">
        <p class="stat" style="margin:0 0 4px; ${SAIRA} font-size:30px; line-height:1; color:${VIOLET};">${n}</p>
        <p style="margin:0; ${MONO} font-size:10px; line-height:14px; letter-spacing:.12em; text-transform:uppercase; color:#8a8a8f;">${l}</p>
      </td>`).join('\n      ')}
    </tr></table>
  </td></tr>
${card(`
      <tr><td class="pad" style="padding:26px 28px 28px;">
        ${kicker('01 &nbsp;/&nbsp; Back us in a minute')}
        <div style="height:12px; line-height:12px; font-size:0;">&nbsp;</div>
        ${h2('Three taps', 'that really count.', 22)}
        ${ways(BACK)}
        ${more(DELTAV, 'Open Uplink on DeltaV')}
      </td></tr>`, DEEP)}
${card(`
      <tr><td class="pad" style="padding:26px 28px 28px;">
        <table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 12px;"><tr>
          <td valign="middle" style="padding-right:12px;"><img src="img/badge-book-open.png" width="52" height="46" alt="" style="display:block; border:0;"></td>
          <td valign="middle">${kicker('02 &nbsp;/&nbsp; Operation: Supernova')}</td>
        </tr></table>
        ${h2('How Satellite.im', 'became Uplink.')}
        ${lede('When a star dies, what it throws out becomes the next generation of stars. Satellite.im raised $10.5 million in 2022, ran out of money and went quiet. I never let it go: I kept the name, the server and the code, and came back to it mostly alone. Uplink is what formed from it.')}
        ${checks(STORY_FACTS)}
        ${more(STORY, 'Read Operation: Supernova on Medium')}
      </td></tr>`)}
${card(`
      <tr><td class="pad" style="padding:26px 28px 28px;">
        ${kicker('03 &nbsp;/&nbsp; What we believe')}
        <div style="height:12px; line-height:12px; font-size:0;">&nbsp;</div>
        ${h2('These haven&rsquo;t changed.', 'We&rsquo;ve gotten better at keeping them.')}
        ${checks(BELIEVE)}
      </td></tr>`)}
${card(`
      <tr><td class="pad" style="padding:26px 28px 28px;">
        ${kicker('04 &nbsp;/&nbsp; Where we go next')}
        <div style="height:12px; line-height:12px; font-size:0;">&nbsp;</div>
        ${h2('One person&rsquo;s rebuild,', 'back into a team.', 22)}
        ${ways(NEXT)}
        ${more(STORY, 'The whole plan, in the article')}
      </td></tr>`)}
${card(`
      <tr><td class="pad" align="center" style="padding:34px 28px 32px; text-align:center;">
        <a href="${SITE}" style="text-decoration:none;"><img src="img/logo.png" width="104" height="80" alt="Uplink" style="display:block; margin:0 auto 20px; width:104px; height:auto; border:0;"></a>
        <h2 class="h2" style="margin:0 0 12px; ${SAIRA} font-size:30px; line-height:1.02; letter-spacing:-.01em; text-transform:uppercase; color:#ffffff;">That&rsquo;s the bet now.</h2>
        <p style="margin:0 0 24px; ${SANS} font-size:16px; line-height:1.6; color:#c6c6cb;">Satellite raised a lot of money and nearly disappeared anyway. Uplink came back with almost none, and it&rsquo;s live, open and growing without a dollar of marketing. If that&rsquo;s something you want to use, build on or back, press Believe and come find us.</p>
        ${buttons([DELTAV, 'Believe on DeltaV'], [STORY, 'Read the story'])}
        <p style="margin:26px 0 0; ${SANS} font-size:15px; line-height:1.6; color:#e9e9ec;">&mdash; Matt Wisniewski, founder and CEO, Uplink</p>
        <p style="margin:14px 0 0; ${SANS} font-size:13px; line-height:1.6; color:#8a8a8f;">
          New here? Uplink is free on Android, Mac, Windows, Linux and the web, with no invite or waitlist.<br class="br-d">
          <a href="${SITE}#get" style="color:#c6c6cb; text-decoration:underline;">Download it</a> and <a href="${SITE}docs/alpha/" style="color:#c6c6cb; text-decoration:underline;">join the alpha testers</a>.
        </p>
      </td></tr>`)}

  <tr><td class="gutter pad" align="center" style="padding:22px 28px 0; text-align:center;">
    <p style="margin:0 0 12px; ${SANS} font-size:13px; line-height:1.6; color:#8a8a8f;">
      <a href="${SITE}" style="color:#c6c6cb; text-decoration:underline;">uplinkmessenger.com</a>
      &nbsp;&middot;&nbsp;
      <a href="https://x.com/UplinkMessenger" style="color:#c6c6cb; text-decoration:underline;">@UplinkMessenger on X</a>
      &nbsp;&middot;&nbsp;
      <a href="https://github.com/UplinkMessenger" style="color:#c6c6cb; text-decoration:underline;">Source on GitHub</a>
    </p>
    <p style="margin:0 0 6px; ${SANS} font-size:12px; line-height:1.6; color:#6f6f75;">
      You&rsquo;re getting this because you asked to hear what&rsquo;s next for Uplink.
      <a href="{{UnsubscribeURL}}" style="color:#8a8a8f; text-decoration:underline;">Unsubscribe</a>
    </p>
    <p style="margin:0; ${SANS} font-size:12px; line-height:1.6; color:#6f6f75;">
      {{SenderInfo}}
    </p>
  </td></tr>

</table>
<!--[if mso]></td></tr></table><![endif]-->

</td></tr>
</table>
</body>
</html>
`;

fs.writeFileSync(path.join(DIR, 'index.html'), html.replace('@@NOTES@@', NOTES));
fs.writeFileSync(path.join(DIR, 'emailoctopus.html'), html.replace('@@NOTES@@\n', '').replaceAll('src="img/', `src="${HOSTED}`));
fs.writeFileSync(path.join(DIR, 'subject.txt'), SUBJECT + '\n');
fs.writeFileSync(path.join(DIR, 'preview-text.txt'), PREVIEW + '\n');

const plain = (s) => s.replace(/<[^>]+>/g, '').replace(/&rsquo;/g, '’').replace(/&nbsp;/g, ' ').replace(/&mdash;/g, '—').replace(/&rarr;/g, '→');
const plainWays = (list) => list.map(([, n, , h]) => `- ${n}: ${plain(h)}`).join('\n');
fs.writeFileSync(path.join(DIR, 'plain.txt'), `UPLINK · Operation: Supernova

NOW LISTED ON DELTAV BY MONAD
Believe in what forms next.

${plain('Uplink is now listed on DeltaV, Monad&rsquo;s home for the startups building on it. It&rsquo;s where people follow a project, say they believe in it, and hear from its founders every week. If you&rsquo;ve used Uplink, or you just want a messenger nobody in the middle can read, this is the moment to say so.')}

Believe in Uplink: ${DELTAV}
See the post on X: ${POST}

700+ signed up · 49 releases in 2 weeks · $0 on marketing


01 / BACK US IN A MINUTE
Three taps that really count.

${plainWays(BACK)}

Open Uplink on DeltaV: ${DELTAV}


02 / OPERATION: SUPERNOVA
How Satellite.im became Uplink.

When a star dies, what it throws out becomes the next generation of stars. Satellite.im raised $10.5 million in 2022, ran out of money and went quiet. I never let it go: I kept the name, the server and the code, and came back to it mostly alone. Uplink is what formed from it.

${STORY_FACTS.map((f) => '- ' + plain(f)).join('\n')}

Read Operation: Supernova on Medium: ${STORY}


03 / WHAT WE BELIEVE
These haven't changed. We've gotten better at keeping them.

${BELIEVE.map((b) => '- ' + plain(b)).join('\n')}


04 / WHERE WE GO NEXT
One person's rebuild, back into a team.

${plainWays(NEXT)}

The whole plan, in the article: ${STORY}


THAT'S THE BET NOW.
Satellite raised a lot of money and nearly disappeared anyway. Uplink came back with almost none, and it's live, open and growing without a dollar of marketing. If that's something you want to use, build on or back, press Believe and come find us.

Believe on DeltaV: ${DELTAV}
Read the story: ${STORY}

— Matt Wisniewski, founder and CEO, Uplink

New here? Uplink is free on Android, Mac, Windows, Linux and the web, with no invite or waitlist.
Download it: ${SITE}#get · Join the alpha testers: ${SITE}docs/alpha/

uplinkmessenger.com · @UplinkMessenger on X: https://x.com/UplinkMessenger · Source on GitHub: https://github.com/UplinkMessenger
You're getting this because you asked to hear what's next for Uplink. Unsubscribe: {{UnsubscribeURL}}
{{SenderInfo}}
`);
console.log('written');
