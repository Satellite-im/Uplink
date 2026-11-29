// Pairing a computer with the phone, as the computer section's picture tells it (./pair.js draws it): what is on
// each of the two screens when, when a page's pieces lift off its glass and come home, where the two stand, and
// what the label over them says. Each page is the app's own (site/index.html has them, from lib/desktop/ui/wizard.dart
// and lib/ui/computers.dart), and they come in the order the app has them:
//
//   the computer shows its code, and the code lifts off the glass          the phone is at "Pair a computer"
//   "Scan the code" is pressed: the camera opens, finds the code, reads it
//   the phone looks for the computer ("Looking for …")
//   both show six digits, lifted off both screens to be compared
//   "They match" is pressed on the phone, then on the computer
//   paired: the computer has the conversations                             the phone says so
//   and then the phone is at the conversation the computer has open: what is written on the one is in both
//
// Every time here is a second of one loop.
import { clamp01, io } from './stage.js';

/** The loop, in seconds. */
export const L = 21.5;

export const T = {
  up: 0.35, // the code begins to leave the computer's glass
  tapScan: 1.45, // "Scan the code" is pressed
  see: 2.0, // the camera opens
  aimed: 4.0, // the phone has the code square in its view
  read: 4.4, // and reads it
  find: 4.9, // the camera closes: the computer is looked for
  digits: 6.9, // both show the six digits
  tapPhone: 10.2, // "They match", on the phone
  tapDesk: 11.3, // and on the computer
  done: 11.8, // paired
  tapDone: 13.7, // "Done", on the phone
  chat: 14.0, // the phone is at the conversation the computer has open
  say: 15.9, // something is written on the computer: it is in both
  settle: 19.5, // the pieces come home
  end: 20.5, // and the pages turn back to the first
};

const smooth = (a, b, x) => { const t = clamp01((x - a) / (b - a)); return t * t * (3 - 2 * t); };

export default {
  length: L,
  T,
  /** The moment shown where motion is asked to be reduced: the six digits, off both screens. */
  rest: T.digits + 2.4,
  /** Where the two stand, in the stage's own lengths (the laptop is 780 across): the laptop's place, its turn in
   *  degrees and how far its lid is open; the phone's place and turn as it is held to be read (`rest`) and where it
   *  is brought to scan (`scan`: which way it faces then is worked out, its lens on the code), and its size; what
   *  the camera looks at; how much room it all takes (the stage is fitted to that); the stage's own tilt and turn,
   *  and how much further it turns while the pages are apart. The phone is as large beside the laptop as that
   *  phone is beside a laptop (a first go drew it a third larger, to be read: Matt, "the aspects seem a bit off"). */
  place(small) {
    return small
      ? { laptop: { p: [-40, -150, -240], r: [0, 10, 0], lid: 101 }, phone: { rest: { p: [345, -165, 400], r: [-5, -10, 2.5] }, scan: { p: [200, -135, 520] }, s: 1.02 }, look: [15, 20, 0], span: [950, 800], tilt: 9, yaw: -3, turn: -4 }
      : { laptop: { p: [-60, -150, -240], r: [0, 12, 0], lid: 101 }, phone: { rest: { p: [372, -150, 400], r: [-5, -12, 2.5] }, scan: { p: [215, -120, 520] }, s: 1.02 }, look: [22, 25, 0], span: [990, 800], tilt: 9, yaw: -4, turn: -7 };
  },
  /** Which page each screen is on at `t`. */
  pages(t) {
    return {
      desk: t < T.digits || t >= T.end ? 'code' : t < T.done ? 'digits' : 'app',
      phone: t < T.see || t >= T.end ? 'start' : t < T.find ? 'scan' : t < T.digits ? 'find' : t < T.done ? 'digits' : t < T.chat ? 'done' : 'chat',
    };
  },
  /** When the page a screen is on at `t` came on (before 0, for one that was on as the loop came round). */
  since(page, t) {
    switch (page) {
      case 'code': case 'start': return t >= T.end ? T.end : T.end - L;
      case 'scan': return T.see;
      case 'find': return T.find;
      case 'digits': return T.digits;
      case 'chat': return T.chat;
      default: return T.done;
    }
  },
  /** When each page's pieces leave the glass (out), are all out (held), are drawn back (back) and have landed
   *  (home). Of the computer's first page only the code lifts, and it stays out until the digits come. */
  lift: {
    desk: {
      code: { out: T.up, held: T.up + 1.3, back: T.digits - 0.95, home: T.digits - 0.08 },
      digits: { out: T.digits + 0.3, held: T.digits + 1.6, back: T.done - 0.85, home: T.done - 0.05 },
      app: { out: T.done + 1.5, held: T.done + 2.9, back: T.settle, home: T.settle + 0.86 },
    },
    phone: {
      start: { out: 0.25, held: 1.5, back: T.tapScan + 0.1, home: T.tapScan + 0.96 },
      scan: { out: T.see + 0.5, held: T.see + 1.8, back: T.find - 0.9, home: T.find - 0.04 },
      find: { out: T.find + 0.25, held: T.find + 1.5, back: T.digits - 0.9, home: T.digits - 0.04 },
      digits: { out: T.digits + 0.3, held: T.digits + 1.6, back: T.done - 0.85, home: T.done - 0.05 },
      done: { out: T.done + 0.35, held: T.done + 1.5, back: T.tapDone - 0.55, home: T.chat - 0.02 },
      chat: { out: T.chat + 0.7, held: T.chat + 2, back: T.settle, home: T.settle + 0.86 },
    },
  },
  /** What is written on the computer once the two are paired: how long after its page each screen has it (the
   *  phone a moment after the computer, which sends through it). */
  said: { desk: T.say - T.done, phone: T.say + 0.4 - T.chat },
  /** How much the stage is turned for pages that are apart, 0 to 1: from the digits on, until the pieces come home. */
  far: (t) => io(clamp01((t - T.digits - 0.3) / 1.5)) * (1 - io(clamp01((t - T.settle) / 0.9))),
  /** How far the phone is brought to the code, 0 held to be read and 1 scanning. */
  aim: (t) => smooth(T.see - 0.75, T.see + 0.25, t) * (1 - smooth(T.find - 0.15, T.find + 0.95, t)),
  /** How far off the code the phone still points as it finds it, 1 to 0. */
  off: (t) => 1 - io(clamp01((t - T.see + 0.2) / (T.aimed - T.see + 0.2))),
  /** How much of the camera's picture shows on the phone, 0 to 1. */
  seeing: (t) => smooth(T.see, T.see + 0.35, t) * (1 - smooth(T.find - 0.3, T.find, t)),
  /** The light from the lens to the code: how strong, and whether the code is held (its corners marked). */
  rays: (t) => smooth(T.see + 0.2, T.see + 0.9, t) * (1 - smooth(T.read + 0.1, T.find, t)),
  held: (t) => smooth(T.aimed - 0.25, T.aimed + 0.1, t) * (1 - smooth(T.find - 0.25, T.find + 0.1, t)),
  /** The line between the two, once the phone has the code: how strong (it is found, then sealed). */
  linked: (t) => smooth(T.read, T.find + 0.4, t) * (1 - smooth(T.settle + 0.2, T.end, t)),
  sealed: (t) => smooth(T.done - 0.1, T.done + 0.5, t),
  /** The digits being the same on both: the line between them, and the mark on each. */
  same: (t) => smooth(T.digits + 1.5, T.digits + 2.1, t) * (1 - smooth(T.done - 0.9, T.done - 0.5, t)),
  /** What the label says: which of its lines, by number. */
  step: (t) => (t < T.read || t >= T.end ? 0 : t < T.digits ? 1 : t < T.done ? 2 : t < T.chat + 0.6 ? 3 : 4),
  steps: [
    { icon: 'qr-code', words: 'Scan the code' },
    { icon: 'wifi', words: 'Finding your computer' },
    { icon: 'shield-check', words: 'The same six digits on both' },
    { icon: 'lock', words: 'Paired, and sealed between the two', gold: true },
    { icon: 'message-circle', words: 'The same conversation on both', gold: true },
  ],
  /** A button held down: which (by what it is called in the page), on which screen and page, and from when. */
  taps: [
    { screen: 'phone', page: 'start', sel: '.js-scan', at: T.tapScan },
    { screen: 'phone', page: 'digits', sel: '.js-match', at: T.tapPhone },
    { screen: 'desk', page: 'digits', sel: '.js-match', at: T.tapDesk },
    { screen: 'phone', page: 'done', sel: '.js-done', at: T.tapDone },
  ],
};
