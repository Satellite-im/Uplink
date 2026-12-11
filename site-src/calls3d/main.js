// The page's 3D pictures after the hero, in one file (site/calls3d.js, built by tool/build-calls3d.mjs): the calls
// section's (./calls.js: a microphone, a laptop, a cable, and the sound crossing between them) and the computer
// section's (./pair.js: a laptop's code scanned by a phone, and the two linked). They share a stage (./stage.js),
// the laptop (./thin.js, ./laptop.js) and three.js, which is why they are one file: the page fetches it as the
// first of the two comes near.
//
// Each picture begins when its own stage comes near (its models are fetched then, not before), or at once where
// the page's address holds it at a moment: ?c3t=6.5 for the calls section, ?p3t=8 for the computer section.
import { makeLaptop } from './laptop.js';
import { loadThin } from './thin.js';
import { loadMic, makeMic } from './mic.js';
import { loadHandset, makeHandset } from './handset.js';
import { startCalls } from './calls.js';
import { startPair } from './pair.js';
import { startCommunity } from './community.js';
import { loadDuo } from '../hero3d/duo.js';
import { makePhone } from '../hero3d/phone.js';

const query = new URLSearchParams(location.search);
const fonts = () => Promise.race([document.fonts ? document.fonts.ready : Promise.resolve(), new Promise((r) => setTimeout(r, 2500))]);

/** Runs `go` once `stage` is near the window, or now where the address holds this picture at a moment. */
function near(stage, hold, go) {
  if (query.has(hold) || !('IntersectionObserver' in window)) return go();
  const io = new IntersectionObserver((es) => { if (es.some((e) => e.isIntersecting)) { io.disconnect(); go(); } }, { rootMargin: '900px' });
  io.observe(stage);
}

// Each thing's model, where the site has it; our own plain one where it has not, or it cannot be read.
const laptop = (plain) => (plain ? Promise.reject() : loadThin('/model/laptop.bin')).catch(() => makeLaptop());

const callsStage = document.getElementById('calls-stage'), callsBox = document.getElementById('c3');
if (callsStage && callsBox && callsBox.querySelector('.c3-screen')) {
  near(callsStage, 'c3t', () => {
    const plain = query.has('c3plain');
    const mic = (plain ? Promise.reject() : loadMic('/model/mic.bin')).catch(() => makeMic());
    Promise.all([laptop(plain), mic, fonts()]).then(([l, m]) => {
      try { startCalls(callsStage, callsBox, l, m); } catch (e) { callsBox.classList.remove('c3-live'); console.error('calls3d', e); }
    });
  });
}

const pairStage = document.getElementById('pair-stage'), pairBox = document.getElementById('p3');
if (pairStage && pairBox && pairBox.querySelector('.c3-screen')) {
  near(pairStage, 'p3t', () => {
    const plain = query.has('p3plain');
    const phone = (plain ? Promise.reject() : loadHandset('/model/phone.bin')).catch(() => makeHandset());
    Promise.all([laptop(plain), phone, fonts()]).then(([l, p]) => {
      try { startPair(pairStage, pairBox, l, p); } catch (e) { pairBox.classList.remove('c3-live'); console.error('pair3d', e); }
    });
  });
}

// The community section's: the hero's phone, shut, with a channel on its outer screen (./community.js).
const communityStage = document.getElementById('community-stage'), communityBox = document.getElementById('m3');
if (communityStage && communityBox && communityBox.querySelector('.c3-screen')) {
  near(communityStage, 'm3t', () => {
    const plain = query.has('m3plain');
    const duo = (plain ? Promise.reject() : loadDuo('/model/duo.bin')).catch(() => makePhone());
    Promise.all([duo, fonts()]).then(([d]) => {
      try { startCommunity(communityStage, communityBox, d); } catch (e) { communityBox.classList.remove('c3-live'); console.error('community3d', e); }
    });
  });
}
