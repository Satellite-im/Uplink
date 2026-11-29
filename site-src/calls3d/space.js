// A person's row in the space on the laptop's screen (site/mock/h3-space.css's `.h3s-person`, as the app draws it:
// lib/ui/space_designs/telegram.dart): their face with its rings, what they are doing, and their microphone's mark.

/** The pieces of `who`'s row in `pane` that change as they talk. */
export function person(pane, who) {
  const row = pane.querySelector(`.h3s-person[data-who="${who}"]`);
  return { row, rings: row.querySelector('[data-gm-ripple]'), state: row.querySelector('.h3s-person__state'), mic: row.querySelector('.h3s-mic'), talking: null };
}

/** `p` as loud as `level` (0 to 1): the rings round their face, and "talking" in green with the microphone's mark
 *  green and a little larger, as the app has someone who is; "listening" again once they stop. */
export function talk(api, p, level) {
  api.level(p.rings, level);
  const talking = level > 0.12;
  if (talking === p.talking) return;
  p.talking = talking;
  p.state.textContent = talking ? 'talking' : 'listening';
  p.state.classList.toggle('h3s-person__state--talking', talking);
  p.mic.classList.toggle('h3s-mic--talking', talking);
  p.rings.classList.toggle('is-speaking', talking);
}
