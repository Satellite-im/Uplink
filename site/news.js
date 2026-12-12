/* The newsletter card (#news in index.html): an email address into Matt's EmailOctopus list.

   It sends what EmailOctopus's own form for that list sends (its embed is https://eomail5.com/form/<FORM>.js, a pop-up
   over the page, so the card is drawn here and does its part): the address as field_0, its empty honeypot, and an
   invisible reCAPTCHA's answer, urlencoded, to the form's address, which answers in JSON ({success} or {error: {code}}).
   Google's reCAPTCHA is fetched only once someone starts on the card, not for everyone who opens the page. Matt,
   2026-11-30: "add a spot on the website to allow users to sign up for our newsletter through email octopus". */
(() => {
  'use strict';
  const FORM = '46bb4b2c-ecf6-11f1-97d4-1d6feacfdcfc';
  const ACTION = 'https://eomail5.com/form/' + FORM;
  const HONEYPOT = 'hpc4b27b6e-eb38-11e9-be00-06b4694bee2a';
  const SITEKEY = '6LdG8skrAAAAAHG0XCORv-FkbuhBc3caWlOFamMH';
  const SAY = {
    done: "You're on the list. Thanks!",
    missing: 'Your email address, first.',
    invalid: "That email address doesn't look right.",
    bot: "That didn't look like a person signing up. Please try again.",
    loadFailed: "The sign-up couldn't load. Reload the page and try again.",
    failed: 'Something went wrong. Please try again in a moment.',
  };

  const card = document.getElementById('news');
  if (!card) return;
  const form = card.querySelector('form'), email = form.querySelector('input[type=email]');
  const button = form.querySelector('button'), said = card.querySelector('.news-said');
  const say = (text, ok) => { said.textContent = text; said.classList.toggle('is-ok', !!ok); };
  // The list's real count: /newsletter.json, which a timer on the box keeps from EmailOctopus (tool/deploy-newsletter.mjs;
  // Matt, 2026-12-11: "tie into the emailoctopus api somehow to show the real ... newsletter user signups"). Where it
  // doesn't answer (a copy of the site run locally, say) the card shows no count.
  const count = card.querySelector('.news-count');
  if (count) fetch('/newsletter.json', { cache: 'no-cache' }).then((r) => (r.ok ? r.json() : null)).then((d) => {
    const n = d && Number(d.subscribed);
    if (!Number.isFinite(n) || n <= 0) return;
    count.querySelector('b').textContent = n.toLocaleString('en-US');
    count.hidden = false;
  }).catch(() => {});
  // The card's outcome, never the address (site/stats.js).
  const stat = (result) => { try { window.uplinkStats && window.uplinkStats('site_newsletter_signup', { result }); } catch (_) {} };

  // reCAPTCHA, invisible, fetched the first time someone touches the card. ready resolves to the widget's id.
  let ready = null, answer = null;
  const recaptcha = () => ready || (ready = new Promise((resolve, reject) => {
    const name = 'newsRecaptcha' + Date.now();
    window[name] = () => {
      const box = document.createElement('div');
      form.appendChild(box);
      resolve(window.grecaptcha.render(box, {
        sitekey: SITEKEY, size: 'invisible', badge: 'inline', isolated: true,
        callback: (token) => { const a = answer; answer = null; if (a) a(token); },
        'error-callback': () => { const a = answer; answer = null; if (a) a(null); },
      }));
    };
    const s = document.createElement('script');
    s.src = 'https://www.recaptcha.net/recaptcha/api.js?onload=' + name + '&render=explicit';
    s.async = true;
    s.onerror = () => { ready = null; reject(new Error('recaptcha')); };
    document.head.appendChild(s);
  }));
  email.addEventListener('focus', () => { recaptcha().catch(() => {}); stat('started'); }, { once: true });

  form.addEventListener('submit', async (e) => {
    e.preventDefault();
    const address = email.value.trim();
    if (form.elements[HONEYPOT].value) return say(SAY.bot);
    if (!address) { email.focus(); return say(SAY.missing); }
    if (!/\S+@\S+\.\S+/.test(address)) { email.focus(); return say(SAY.invalid); }
    button.disabled = true;
    card.classList.add('is-busy');
    say('');
    let widget = null;
    try {
      try { widget = await recaptcha(); } catch (_) { return say(SAY.loadFailed); }
      const token = await new Promise((resolve) => { answer = resolve; window.grecaptcha.execute(widget); });
      if (!token) return say(SAY.bot);
      const body = new URLSearchParams({ field_0: address, [HONEYPOT]: '', 'recaptcha-response': token });
      const r = await (await fetch(ACTION, { method: 'POST', mode: 'cors', cache: 'no-cache', body })).json();
      if (r && r.success) {
        card.classList.add('is-done');
        form.hidden = true;
        stat('done');
        return say(SAY.done, true);
      }
      const code = r && r.error && r.error.code;
      say(code === 'BOT_SUBMISSION' ? SAY.bot : code === 'INVALID_PARAMETERS' ? SAY.invalid : SAY.failed);
      stat(code === 'BOT_SUBMISSION' ? 'bot' : code === 'INVALID_PARAMETERS' ? 'invalid' : 'failed');
    } catch (_) {
      say(SAY.failed);
    } finally {
      button.disabled = false;
      card.classList.remove('is-busy');
      if (widget !== null && !card.classList.contains('is-done')) try { window.grecaptcha.reset(widget); } catch (_) {}
    }
  });
})();
