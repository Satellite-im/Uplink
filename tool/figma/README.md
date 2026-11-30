# The app in Figma

Every screen the tests draw, rebuilt in the Figma file "Uplink — App Screens & Kit"
(https://www.figma.com/design/LQP4IUG0g1V5SyhLvaknc4) as layers bound to the token variables: phone, unfolded
(a foldable opened, 750 x 832) and desktop (1280 x 800), light and dark.

Nothing is drawn by hand. The tests paint each screen once more into a recording canvas
(`test/support/figma_dump.dart`), which writes down every box, text, icon, picture and clip where the app put it;
these scripts tidy that, match each colour to its token and send it to the file, where `rebuild.js` builds the frames.

## Steps

1. **Dump the screens.** Every test that takes a picture for `test/shots` writes a dump instead (the comparator is
   swapped in `test/flutter_test_config.dart` while `FIGMA_DUMP` is set; `test/shots` is left alone):

   ```bash
   FIGMA_DUMP=$PWD/build/figma FIGMA_SIZES=all flutter test --update-goldens $(grep -rl "space_call_harness\|shots/\|matchesGoldenFile" test | grep '_test\.dart$' | sort -u)
   ```

   `build/figma/<phone|unfolded|desktop>/` then holds `<shot>-<light|dark>.json`, the pictures under `img/`, the
   test's own picture of each under `ref/`, and `tokens.json`. `FIGMA_SIZES=all` draws each phone screen twice
   more, opened out and in a computer's window (with the desktop platform's tokens), and puts it back.

2. **Pack them.** `node tool/figma/pack.mjs build/figma/phone` (and `unfolded`, `desktop`) writes
   `bundles/*.svg`, a dozen screens of one page each, and `bundles.json`. `node tool/figma/push.mjs code | vars
   <dir> | icons <dir>` writes the builder, the variables and the icon components the same way.

3. **Send them.** Each SVG is uploaded with the Figma MCP's `upload_assets` (to the `_import` page; the builder to
   `_tools`): `node tool/figma/push.mjs upload <file> <url> ...` posts them and prints the node each became.

4. **Build them.** A `use_figma` call runs the builder stored on `_tools` with `{op: 'vars' | 'icons' | 'build'}`
   and the imported nodes' ids. A screen built again goes into the frame it had, so links to frames stay good.

   Other ops: `foundations` (the Foundations page, from the variables), `kit` (the Components page, from
   `KIT=1 node tool/figma/pack.mjs build/figma/phone`, which writes `bundles/kit-*.svg`: each recurring widget of
   the app a component set, its variants the different looks it takes across the screens), `index` (the Cover: every
   frame by page and size, each name a link to it) and `clear` (empties `_import`).

5. **Check them.** `python3 tool/figma/compare.py <ref.png> <figma.png> <out.png>` puts the test's picture, the
   frame's and their difference side by side.

## What differs from the app, and why

- Figma's Inter is 3.x; the app's is Inter 4. Its letters run up to a percent wider and its figures about 3.5%
  (tabular by default). A line the app laid out as one stays one line, as wide as Figma needs.
- A colour seen through (a token at a share of its alpha) is written as the colour it is: Figma gives a paint bound
  to a variable no opacity of its own. Whole colours are bound.
- Emoji standing alone (a reaction, a big emoji) are the app's own picture of them: Figma draws its own emoji, and
  some (the heart) not in colour at all. Emoji inside a sentence stay text.
- A highlight behind words (a mention) is a box under the text.
- Curves a painter drew (not an icon, a decoration or a text) come back as short lines half a unit apart; a gradient
  a painter drew, a text a painter laid out, and pictures come back as images.

## Limits found the hard way

- The import page cannot be read once it holds more than about 30 MB of uploads: send one size at a time
  (`tool/figma/round.sh`), build it, then the next. A page that will not open is removed and made again.
- A build of more than three or four bundles in one call can time out in the reply though it finishes; an upload
  still on `_import` afterwards is one that did not.
- The first-run flow's pictures are `flow-NN-…` (test/screens_test.dart, `_onboardingFlow`), on the page
  "Onboarding flow", one row a size.
