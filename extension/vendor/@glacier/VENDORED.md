# Vendored Glacier (web)

The Glacier UI kit the popup is drawn with, so it looks like the app (Matt, 2026-11-21: "Rebuild the chrome extension
UI ... to use glacier UI kit so it matches the app").

- `react/`: `@glacier/react` 0.1.0, the compiled kit (`dist/index.js`, `dist/index.d.ts` and the `dist/styles.css` its
  class names match), built from the kit's own source: github.com/InfamousVague/GlacierUI at
  `0c5b9094390b974e68e162e9607338e093fbf06a`, `npm ci --ignore-scripts && npm run gen && npm run build -w @glacier/react`.
  Copy the files together, never one: a stylesheet whose hashes don't match the JS unstyles every component. Until
  2026-12-11 these files were in no repository (`.gitignore`'s `dist/` caught them), so the extension could not be
  built from a clone (audit of that date, L8).
- `tokens/tokens.css`: the kit's design tokens, the same file as `messaging/packages/glacier/assets/css/tokens.css`.

The app's own ink palette is laid over them from `messaging/assets/css/ink.css` at build time (build.mjs). Edit the kit
upstream in Ghost.md and copy it back here, rather than diverging.
