/* Blends, on the landing page (site/mock/blends.css says what is drawn), played through while it is on screen.

   The markup is the still picture: the three lights together, the blend's chat full. While the board is on screen
   this plays the story over and over, every moment worked out from the time alone (so a frame skipped or a tab
   hidden never leaves it half way):

     the host's circle opens its space to blend: its light is on, the others' faint
     its invite goes to each circle in turn, and each lights up as it joins (the chat says so, as the app does)
     the lights are drawn together; the call fills; the circles talk, each name with its circle's pill
     each circle's own spaces show, locked, at its edge: only the blend is shared

   Nothing moves under prefers-reduced-motion: the still picture stays. */
(() => {
  'use strict';
  const L = 20; // the loop, in seconds
  const T = { code: 2.6, toG: 3.4, inG: 4.5, toB: 5.0, inB: 6.1, codeOff: 6.4, merge: 7.2, call: 8.0, own: 15.2, part: 19.4 };
  const SAID = [ // [when, circle, who, words]: the circle as its letter (r the host's, g, b), who null for you
    [8.6, 'r', 'Maya Chen', 'Starting the movie in 10, hop in'],
    [10.0, 'g', 'Kofi Mensah', 'bringing the synth for the intermission 🎹'],
    [11.4, 'b', 'Lena Novak', 'first time in here, hi everyone!'],
    [12.8, 'r', null, 'Saving you all a seat'],
  ];
  const NAME = { r: 'Night Owls', g: 'Synth Club', b: 'Pixel Guild' };
  const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

  function start(root) {
    const $ = (s) => root.querySelector(s);
    const discs = {}, tags = {};
    for (const d of root.querySelectorAll('.bl-disc')) discs[d.dataset.c] = d;
    for (const l of root.querySelectorAll('.bl-label')) tags[l.dataset.c] = l.querySelector('.js-tag');
    const steps = [...root.querySelectorAll('.bl-steps li')];
    const code = $('.bl-code'), sub = $('.js-sub'), thread = $('.js-thread');
    const flag = (name, on) => { if (on) root.setAttribute(name, ''); else root.removeAttribute(name); };

    let shown = ''; // what the thread has, so it is written again only when that changes
    const render = (t) => {
      const inG = t >= T.inG, inB = t >= T.inB;
      const step = t < T.code ? 0 : t < T.merge ? 1 : t < T.own ? 2 : 3;
      steps.forEach((li, i) => { li.classList.toggle('is-on', i === step); li.classList.toggle('is-done', i < step); });

      flag('data-merged', t >= T.merge && t < T.part);
      flag('data-blend-on', inG);
      flag('data-call', t >= T.call && t < T.part);
      flag('data-own', t >= T.own && t < T.part);
      discs.r.classList.add('is-in');
      discs.g.classList.toggle('is-in', inG);
      discs.b.classList.toggle('is-in', inB);
      discs.g.classList.toggle('is-pop', inG && t < T.inG + 0.35);
      discs.b.classList.toggle('is-pop', inB && t < T.inB + 0.35);
      tags.r.textContent = t < T.inG ? 'Open to blend' : 'Host';
      tags.g.textContent = inG && t < T.merge ? 'Joined' : '';
      tags.b.textContent = inB && t < T.merge ? 'Joined' : '';

      code.classList.toggle('is-on', t >= T.code && t < T.codeOff);
      code.dataset.at = t < T.toG ? 'r' : t < T.toB ? 'g' : 'b';

      const joined = ['r', ...(inG ? ['g'] : []), ...(inB ? ['b'] : [])];
      sub.textContent = joined.length < 2 ? 'Night Owls · Open to blend' : 'Blend · ' + joined.map((c) => NAME[c]).join(' + ');

      // The chat: what the app says as each circle comes in, then what is said once the lights meet.
      const lines = [];
      if (!inG) lines.push(['note', 'Open to blend. No other circle yet: invite one']);
      if (inG) lines.push(['note', `<b>${NAME.g}</b> joined Friday hang`]);
      if (inB) lines.push(['note', `<b>${NAME.b}</b> joined Friday hang`]);
      for (const s of SAID) if (t >= s[0] && t < T.part) lines.push(['msg', ...s.slice(1)]);
      const key = JSON.stringify(lines);
      if (key !== shown) {
        const had = shown ? JSON.parse(shown).length : 0, grew = shown && key.startsWith(shown.slice(0, -1));
        shown = key;
        const html = lines.map(([kind, c, who, words], i) => {
          const still = grew && i < had ? ' style="animation:none"' : '';
          if (kind === 'note') return `<div class="bl-note"${still}>${c}</div>`;
          const pill = `<span class="bl-pill">${NAME[c]}</span>`;
          return who
            ? `<div class="bl-msg" data-h="${c}"${still}><span class="bl-who">${esc(who)} ${pill}</span><span class="bl-bubble">${esc(words)}</span></div>`
            : `<div class="bl-msg bl-msg--out" data-h="${c}"${still}>${pill}<span class="bl-bubble">${esc(words)}</span></div>`;
        });
        thread.innerHTML = html.join('');
      }
    };

    let t0 = 0, raf = 0, on = false;
    const frame = () => { render(((performance.now() - t0) / 1000) % L); raf = requestAnimationFrame(frame); };
    const play = () => { if (on) return; on = true; root.setAttribute('data-run', ''); t0 = performance.now(); render(0); raf = requestAnimationFrame(frame); };
    const stop = () => { on = false; cancelAnimationFrame(raf); };
    new IntersectionObserver((seen) => { for (const e of seen) (e.isIntersecting ? play : stop)(); }, { threshold: 0.25 }).observe(root);
  }

  const go = () => {
    if (matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    for (const root of document.querySelectorAll('[data-blend]')) start(root);
  };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', go); else go();
})();
