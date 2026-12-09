// Writes index.html (pictures from img/, with the notes) and emailoctopus.html (pictures at their hosted addresses,
// notes taken out) for the Stardust email, plus subject.txt, preview-text.txt and plain.txt.
//
//   node email/2026-12-stardust/build.cjs
//
// The pictures go live at https://satellite.im/email/2026-12-stardust/ once img/ is copied to site/email/2026-12-stardust/
// and the site is deployed.
const fs = require('fs');
const path = require('path');
const DIR = __dirname;
const HOSTED = 'https://satellite.im/email/2026-12-stardust/';

const SUBJECT = 'Stardust is a token now. Here’s how to earn it.';
const PREVIEW = 'Invite friends, run a relay or find bugs. Spend it on your look or VPN data, or withdraw it to your wallet. On Monad testnet now, carried over to mainnet.';

const MONO = "font-family:ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;";
const SAIRA = "font-family:'Saira', 'Arial Black', 'Helvetica Neue', Arial, sans-serif; font-style:italic; font-weight:900;";
const SANS = "font-family:-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif;";
const GOLD = '#f4c869';

const kicker = (text, size = 12) => `<p style="margin:0; ${MONO} font-size:${size}px; line-height:16px; letter-spacing:.14em; text-transform:uppercase; color:${GOLD};">${text}</p>`;
const h2 = (a, b, mb = 14) => `<h2 class="h2" style="margin:0 0 ${mb}px; ${SAIRA} font-size:30px; line-height:1.02; letter-spacing:-.01em; text-transform:uppercase; color:#ffffff;">${a}<br><span class="em" style="color:#b4b4b9;">${b}</span></h2>`;
const lede = (text, mb = 20) => `<p style="margin:0 0 ${mb}px; ${SANS} font-size:16px; line-height:1.6; color:#c6c6cb;">${text}</p>`;
const check = (text, last) => `<p style="margin:0 0 ${last ? 0 : 8}px; ${SANS} font-size:14px; line-height:1.5; color:#e9e9ec;"><img src="img/small-circle-check.png" width="16" height="16" alt="" style="display:inline-block; vertical-align:-3px; margin-right:8px; border:0;">${text}</p>`;
const checks = (list) => `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="border-top:1px solid #2a2a31;"><tr><td style="padding:16px 0 0;">
          ${list.map((t, i) => check(t, i === list.length - 1)).join('\n          ')}
        </td></tr></table>`;
const more = (href, text) => `<p style="margin:22px 0 0; ${SANS} font-size:15px; line-height:1.4;"><a href="${href}" style="color:#ffffff; font-weight:700; text-decoration:underline; text-decoration-color:${GOLD}; text-underline-offset:4px;">${text}</a><span style="color:${GOLD};">&nbsp;&rarr;</span></p>`;
const card = (inner) => `
  <tr><td class="gutter" style="padding:0 16px 20px;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#0d0d12" style="background:#0d0d12; border:1px solid #2a2a31; border-radius:14px; border-collapse:separate;">${inner}
    </table>
  </td></tr>`;
const stickerKicker = (stk, text) => `<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 12px;"><tr>
          <td valign="middle" style="padding-right:12px;"><img src="img/stk-${stk}.png" width="48" height="42" alt="" style="display:block; border:0;"></td>
          <td valign="middle">${kicker(text)}</td>
        </tr></table>`;
// A screen drawn for a computer, and one drawn for a phone in its place on a narrow screen.
const screen = (name, href, alt, altM) => `
      <tr><td style="padding:16px 16px 0;">
        <a href="${href}" style="text-decoration:none;">
          <img class="d-only" src="img/${name}.jpg" width="534" alt="${alt}" style="display:block; width:100%; max-width:534px; height:auto; border:0; border-radius:10px;">
          <!--[if !mso]><!--><img class="m-only" src="img/${name}-m.jpg" width="334" alt="${altM}" style="display:none; width:100%; max-height:0; overflow:hidden; mso-hide:all; border:0; border-radius:10px;"><!--<![endif]-->
        </a>
      </td></tr>`;
// One way to earn or spend: the kit's icon as a badge, a name, what it's worth, and a line on how.
const way = ([badge, name, worth, how], last) => `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 ${last ? 0 : 18}px;"><tr>
          <td width="62" valign="top" style="width:62px; padding-top:1px;"><img src="img/badge-${badge}.png" width="52" height="46" alt="" style="display:block; border:0;"></td>
          <td valign="top">
            <p style="margin:0 0 3px; ${SANS} font-size:15px; line-height:1.4; font-weight:700; color:#ffffff;">${name}</p>
            <p style="margin:0 0 5px; ${MONO} font-size:11px; line-height:15px; letter-spacing:.1em; text-transform:uppercase; color:${GOLD};">${worth}</p>
            <p style="margin:0; ${SANS} font-size:14px; line-height:1.55; color:#c6c6cb;">${how}</p>
          </td>
        </tr></table>`;
const ways = (list) => list.map((w, i) => way(w, i === list.length - 1)).join('\n        ');

const EARN = [
  ['sparkles', 'Join Uplink', '1,000 to start', 'Every new account starts with 1,000 Stardust. It unlocks once your account and phone number are 30 days old, then it&rsquo;s yours to spend or withdraw.'],
  ['user-plus', 'Invite friends', 'Up to 750 a friend', '50 when a friend joins with your code, 200 more once they&rsquo;ve been active for 15 days, and 500 more when they verify their phone number.'],
  ['hard-drive', 'Run a relay', 'Up to 200 a day', '20 a day for keeping a relay of your own up, plus 1 for every 10 MB it carries. Paid each morning for the day before.'],
  ['bug', 'Find bugs', 'Bug bounties', 'Report a bug through Share feedback with your username, and the team pays a bounty for it.'],
  ['send', 'Get thanked', 'Up to 100 at a time', 'Friends can send you Stardust right in a chat, with a note, to say thanks.'],
];
const SPEND = [
  ['wand-sparkles', 'Your look', '500 to 5,000', 'Name effects, picture borders, profile effects, frames and nameplates like Galaxy, each with levels to unlock.'],
  ['globe', 'VPN data', '200 a GB', 'More data for Uplink&rsquo;s VPN past the free 5 GB a month, in packs of 1, 5 or 20 GB. What you buy carries over.'],
  ['send', 'Thank a friend', 'Up to 100 at a time', 'Send Stardust in a chat, with a note of up to 80 characters.'],
  ['wallet', 'Withdraw it', 'A token on Monad', 'Move Stardust you&rsquo;ve earned to the Uplink wallet built into the app, and deposit it back whenever you like.'],
];
const STATS = [['1,000', 'To start'], ['5', 'Ways to earn'], ['200', 'A day per relay']];

const NOTES = `<!--
  Uplink's Stardust email, December 2026 (Matt, 2026-12-09: "a new marketing email for announcing our token and how it
  can be spent ... list the ways people can earn, talk about the fact that it's testnet -> mainnet and we'll transfer
  tokens use iconography"). Built in the look of email/2026-12-private-deals/ and 2026-12-crypto-payments/.

  Subject:    ${SUBJECT}
  Preheader:  ${PREVIEW}

  The pictures (img/) are drawn by draw.cjs: the app's own icons (packages/uplink_icons) as the site's stickers and
  badges, the testnet-to-mainnet tile from the same icons, and the app's real screens (the shop, the Earn Stardust
  guide, nameplates in a members list) from test/shots. None is generated artwork.

  Every figure is the app's (docs-src/pages/stardust.html, vpn.html, lib/ui/stardust_guide.dart, lib/changelog.dart).

  Before sending:
  - Copy img/ to site/email/2026-12-stardust/ and deploy the site, or the pictures don't load.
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

  /* The site's outlined second half of a heading, where the mail app can draw it; grey elsewhere. */
  @supports (-webkit-text-stroke: 1px #fff) {
    .em { color: transparent !important; -webkit-text-stroke: 1.2px #ffffff; }
  }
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
    /* A screen drawn for a phone takes the place of the one drawn for a computer. */
    .d-only { display: none !important; }
    .m-only { display: block !important; max-height: none !important; height: auto !important; }
  }
</style>
</head>
<body style="margin:0; padding:0; background:#040406;">

<div style="display:none; max-height:0; max-width:0; overflow:hidden; opacity:0; color:transparent; font-size:1px; line-height:1px; mso-hide:all;">
  ${PREVIEW}
  &#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;&#847;&zwnj;&nbsp;
</div>

<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#040406" style="background:#040406;">
<tr><td align="center" style="padding:0 0 44px;">

<!--[if mso]><table role="presentation" width="600" align="center" cellpadding="0" cellspacing="0" border="0"><tr><td><![endif]-->
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:600px; margin:0 auto;">

  <tr><td class="gutter" style="padding:26px 16px 14px;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
      <td align="left" valign="middle">
        <a href="https://satellite.im/" style="text-decoration:none;">
          <img src="img/logo.png" width="84" height="64" alt="Uplink" style="display:block; width:84px; height:auto; border:0;">
        </a>
      </td>
      <td align="right" valign="middle" style="${MONO} font-size:11px; line-height:16px; letter-spacing:.14em; text-transform:uppercase; color:#8a8a8f;">
        December 2026
      </td>
    </tr></table>
  </td></tr>

  <tr><td class="gutter pad" style="padding:30px 28px 26px;">
    <table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr><td width="40" height="3" bgcolor="${GOLD}" style="width:40px; height:3px; line-height:3px; font-size:0; background:${GOLD};">&nbsp;</td></tr></table>
    <div style="height:18px; line-height:18px; font-size:0;">&nbsp;</div>
    <table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin:0 0 14px;"><tr>
      <td valign="middle" style="padding-right:12px;"><img src="img/stk-stardust.png" width="48" height="42" alt="" style="display:block; border:0;"></td>
      <td valign="middle">${kicker('Introducing the Stardust token')}</td>
    </tr></table>
    <h1 class="h1" style="margin:0 0 14px; ${SAIRA} font-size:40px; line-height:1.0; letter-spacing:-.01em; text-transform:uppercase; color:#ffffff;">Earn it. Spend it.<br><span class="em" style="color:#b4b4b9;">Keep it.</span></h1>
    ${lede('Stardust, the star beside your name in Uplink, is now a token on Monad. Earn it by bringing friends, running a relay or finding bugs. Spend it on your look or on VPN data, or withdraw it to the wallet that&rsquo;s already built into the app.', 24)}
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="border-top:1px solid #2a2a31; border-bottom:1px solid #2a2a31;"><tr>
      ${STATS.map(([n, l], i) => `<td width="33%" valign="top" style="width:33%; padding:16px 0 14px ${i ? 14 : 0}px;${i ? ' border-left:1px solid #2a2a31;' : ''}">
        <p class="stat" style="margin:0 0 4px; ${SAIRA} font-size:30px; line-height:1; color:${GOLD};">${n}</p>
        <p style="margin:0; ${MONO} font-size:10px; line-height:14px; letter-spacing:.12em; text-transform:uppercase; color:#8a8a8f;">${l}</p>
      </td>`).join('\n      ')}
    </tr></table>
  </td></tr>
${card(`${screen('screen-earn', 'https://satellite.im/docs/stardust/', 'The Earn Stardust guide in Uplink: inviting friends with your code, 50 Stardust when they join, 200 more after 15 active days and 500 more when they verify their number; and linking the Uplink wallet so Stardust can be withdrawn to it.', 'The Earn Stardust guide in Uplink: get your code, share it, and earn as friends settle in.')}
      <tr><td class="pad" style="padding:22px 28px 28px;">
        ${stickerKicker('earn', '01 &nbsp;/&nbsp; Ways to earn')}
        ${h2('Five ways', 'to fill your star.', 22)}
        ${ways(EARN)}
        ${more('https://satellite.im/docs/stardust/', 'Everything about Stardust')}
      </td></tr>`)}
${card(`${screen('screen-shop', 'https://satellite.im/docs/shop/', 'The Uplink shop: your Stardust count, a featured Fireworks profile effect for 500, and name effects; beside it, nameplates behind names in a circle&rsquo;s members list.', 'The Uplink shop: your Stardust count, a featured profile effect for 500, and name effects.')}
      <tr><td class="pad" style="padding:22px 28px 28px;">
        ${stickerKicker('spend', '02 &nbsp;/&nbsp; Ways to spend')}
        ${h2('Wear it,', 'use it, or cash it out.', 22)}
        ${ways(SPEND)}
        ${more('https://satellite.im/docs/shop/', 'Open the shop')}
      </td></tr>`)}
${card(`
      <tr><td style="padding:16px 16px 0;">
        <img class="d-only" src="img/tile-move.jpg" width="534" alt="Stardust moving from Monad&rsquo;s test network to its main network." style="display:block; width:100%; max-width:534px; height:auto; border:0; border-radius:10px;">
        <!--[if !mso]><!--><img class="m-only" src="img/tile-move-m.jpg" width="334" alt="Stardust moving from Monad&rsquo;s test network to its main network." style="display:none; width:100%; max-height:0; overflow:hidden; mso-hide:all; border:0; border-radius:10px;"><!--<![endif]-->
      </td></tr>
      <tr><td class="pad" style="padding:22px 28px 28px;">
        ${stickerKicker('move', '03 &nbsp;/&nbsp; Testnet to mainnet')}
        ${h2('On testnet today.', 'Carried to mainnet.')}
        ${lede('Stardust runs on Monad&rsquo;s test network while Uplink is in alpha, so the bridge between the app and the chain is proven before anything real rides on it. When Stardust moves to Monad&rsquo;s main network, we&rsquo;ll transfer your tokens across. What you earn now is what you&rsquo;ll hold then.')}
        ${checks([
          'Stardust in the app comes with you just as it is',
          'Tokens in your Uplink wallet on testnet will be transferred to mainnet by us',
          'Withdrawing costs a little test MON for now, and the wallet page shows how to get it',
          'We&rsquo;ll email you before the move, with the date',
        ])}
      </td></tr>`)}
${card(`
      <tr><td class="pad" style="padding:26px 28px 26px;">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
          <td width="34" valign="top" style="width:34px; padding-top:1px;"><img src="img/small-lock.png" width="22" height="22" alt="" style="display:block; border:0;"></td>
          <td valign="top">
            <p style="margin:0 0 8px; ${MONO} font-size:11px; line-height:16px; letter-spacing:.14em; text-transform:uppercase; color:${GOLD};">Withdrawing</p>
            <h3 style="margin:0 0 12px; ${SAIRA} font-size:21px; line-height:1.05; text-transform:uppercase; color:#ffffff;">Earned, then yours.</h3>
            ${check('Your welcome gift and what you earn can be withdrawn once your account and phone number are 30 days old')}
            ${check('What a relay earns waits 30 days before it can leave the app')}
            ${check('Stardust from friends, invites and gifts spends in the app, and stays there')}
            ${check('Stardust only ever goes to the wallet linked to your account', true)}
          </td>
        </tr></table>
      </td></tr>`)}
  <tr><td class="gutter" style="padding:0 16px 20px;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#0d0d12" style="background:#0d0d12; border:1px solid ${GOLD}; border-radius:14px; border-collapse:separate;">
      <tr><td class="pad" style="padding:22px 28px 22px;">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
          <td width="34" valign="top" style="width:34px; padding-top:2px;"><img src="img/small-hourglass.png" width="22" height="22" alt="" style="display:block; border:0;"></td>
          <td valign="top"><p style="margin:0; ${SANS} font-size:15px; line-height:1.55; color:#c6c6cb;"><b style="color:#ffffff;">Skip the week&rsquo;s wait.</b> A wallet normally has to be linked for a week before Stardust can go to it. The next 1,000 accounts to link one skip that. Open the Stardust sheet, choose Earn Stardust, then Your wallet.</p></td>
        </tr></table>
      </td></tr>
    </table>
  </td></tr>
${card(`
      <tr><td class="pad" style="padding:26px 28px 26px;">
        <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
          <td width="34" valign="top" style="width:34px; padding-top:1px;"><img src="img/small-mail.png" width="22" height="22" alt="" style="display:block; border:0;"></td>
          <td valign="top">
            <p style="margin:0 0 8px; ${MONO} font-size:11px; line-height:16px; letter-spacing:.14em; text-transform:uppercase; color:${GOLD};">Talk to us</p>
            <h3 style="margin:0 0 10px; ${SAIRA} font-size:21px; line-height:1.05; text-transform:uppercase; color:#ffffff;">What should Stardust buy next?</h3>
            <p style="margin:0; ${SANS} font-size:15px; line-height:1.55; color:#c6c6cb;">Reply to this email and tell us. We read every one.</p>
          </td>
        </tr></table>
      </td></tr>`)}
${card(`
      <tr><td class="pad" align="center" style="padding:34px 28px 32px; text-align:center;">
        <a href="https://satellite.im/" style="text-decoration:none;"><img src="img/logo.png" width="104" height="80" alt="Uplink" style="display:block; margin:0 auto 20px; width:104px; height:auto; border:0;"></a>
        <h2 class="h2" style="margin:0 0 12px; ${SAIRA} font-size:30px; line-height:1.02; letter-spacing:-.01em; text-transform:uppercase; color:#ffffff;">Start with 1,000.</h2>
        <p style="margin:0 0 24px; ${SANS} font-size:16px; line-height:1.6; color:#c6c6cb;">Uplink is free, on your Android phone and your Mac, PC or Linux computer.<br class="br-d"> Or open it in a browser, with nothing to install.</p>
        <table role="presentation" cellpadding="0" cellspacing="0" border="0" align="center" style="margin:0 auto;"><tr>
          <td class="btn-col btn-mid" valign="top" style="padding:0 6px;">
            <table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr>
              <td class="btn" bgcolor="#ffffff" style="background:#ffffff; border:1px solid #ffffff; border-radius:5px;">
                <a href="https://satellite.im/#get" style="display:inline-block; padding:13px 26px; ${SAIRA} font-size:16px; line-height:20px; letter-spacing:.03em; text-transform:uppercase; color:#040406; text-decoration:none;">Download</a>
              </td>
            </tr></table>
          </td>
          <td class="btn-col btn-mid" valign="top" style="padding:0 6px;">
            <table role="presentation" cellpadding="0" cellspacing="0" border="0"><tr>
              <td class="btn" style="border:1px solid #55555c; border-radius:5px;">
                <a href="https://satellite.im/app/" style="display:inline-block; padding:13px 26px; ${SAIRA} font-size:16px; line-height:20px; letter-spacing:.03em; text-transform:uppercase; color:#ffffff; text-decoration:none;">Open in browser</a>
              </td>
            </tr></table>
          </td>
        </tr></table>
        <p style="margin:24px 0 0; ${SANS} font-size:13px; line-height:1.6; color:#8a8a8f;">
          Stardust can&rsquo;t be bought, and testnet tokens have no market value.<br class="br-d">
          Uplink is in alpha: <a href="https://satellite.im/docs/alpha/" style="color:#c6c6cb; text-decoration:underline;">join the alpha testers</a> and tell us what breaks.
        </p>
      </td></tr>`)}

  <tr><td class="gutter pad" align="center" style="padding:22px 28px 0; text-align:center;">
    <p style="margin:0 0 12px; ${SANS} font-size:13px; line-height:1.6; color:#8a8a8f;">
      <a href="https://satellite.im/" style="color:#c6c6cb; text-decoration:underline;">satellite.im</a>
      &nbsp;&middot;&nbsp;
      <a href="https://satellite.im/docs/" style="color:#c6c6cb; text-decoration:underline;">Docs and help</a>
      &nbsp;&middot;&nbsp;
      <a href="https://github.com/Satellite-im/Uplink" style="color:#c6c6cb; text-decoration:underline;">Source on GitHub</a>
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

const plainWays = (list) => list.map(([, n, w, h]) => `- ${n} (${w}): ${h}`).join('\n');
const un = (s) => s.replace(/&rsquo;/g, '’').replace(/&nbsp;/g, ' ');
fs.writeFileSync(path.join(DIR, 'plain.txt'), un(`UPLINK · December 2026

INTRODUCING THE STARDUST TOKEN
Earn it. Spend it. Keep it.

Stardust, the star beside your name in Uplink, is now a token on Monad. Earn it by bringing friends, running a relay or finding bugs. Spend it on your look or on VPN data, or withdraw it to the wallet that's already built into the app.

1,000 to start · 5 ways to earn · 200 a day per relay


01 / WAYS TO EARN
Five ways to fill your star.

${plainWays(EARN)}

Everything about Stardust: https://satellite.im/docs/stardust/


02 / WAYS TO SPEND
Wear it, use it, or cash it out.

${plainWays(SPEND)}

Open the shop: https://satellite.im/docs/shop/


03 / TESTNET TO MAINNET
On testnet today. Carried to mainnet.

Stardust runs on Monad's test network while Uplink is in alpha, so the bridge between the app and the chain is proven before anything real rides on it. When Stardust moves to Monad's main network, we'll transfer your tokens across. What you earn now is what you'll hold then.

- Stardust in the app comes with you just as it is
- Tokens in your Uplink wallet on testnet will be transferred to mainnet by us
- Withdrawing costs a little test MON for now, and the wallet page shows how to get it
- We'll email you before the move, with the date


WITHDRAWING
Earned, then yours.

- Your welcome gift and what you earn can be withdrawn once your account and phone number are 30 days old
- What a relay earns waits 30 days before it can leave the app
- Stardust from friends, invites and gifts spends in the app, and stays there
- Stardust only ever goes to the wallet linked to your account

Skip the week's wait. A wallet normally has to be linked for a week before Stardust can go to it. The next 1,000 accounts to link one skip that. Open the Stardust sheet, choose Earn Stardust, then Your wallet.


TALK TO US
What should Stardust buy next? Reply to this email and tell us. We read every one.


START WITH 1,000.
Uplink is free, on your Android phone and your Mac, PC or Linux computer. Or open it in a browser, with nothing to install.

Download: https://satellite.im/#get
Open in browser: https://satellite.im/app/

Stardust can't be bought, and testnet tokens have no market value.
Uplink is in alpha: join the alpha testers and tell us what breaks. https://satellite.im/docs/alpha/

satellite.im · Docs and help: https://satellite.im/docs/ · Source on GitHub: https://github.com/Satellite-im/Uplink
You're getting this because you asked to hear what's next for Uplink. Unsubscribe: {{UnsubscribeURL}}
{{SenderInfo}}
`));
console.log('written');
