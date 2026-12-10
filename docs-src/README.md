# Uplink's docs

The source of Uplink's user and developer docs, served at https://uplinkmessenger.com/docs/, and of the book
"Uplink: The Complete Guide", at https://uplinkmessenger.com/docs/the_book/ (with an EPUB for Kindle beside it).

- `pages.mjs`: every page, its section, icon, title and summary, in the order the sidebar shows them.
- `pages/*.html`: the pages. Besides plain HTML they use the docs' own tags, which draw the app's screens in its own
  look: `<m-screen>`, `<m-section>`, `<m-row>`, `<m-btn>`, `<m-convo>`, `<m-bubble>`, `<m-menu>`, `<steps>`,
  `<note>`, `<ui>` and others, and icons by the app's names (Lucide's names, drawn from Phosphor's duotone set).
- `api/app-methods.json`: the plugin API reference, written by the app from its own registry.
- `sdk/`: the Uplink SDK's examples, one file per example in each language (`ts`, `rust`, `go`, `dart`), shown on
  the SDK pages by `<sdk-code file="…" region="…"/>`. `node sdk/check.mjs <uplink-sdk checkout>` builds every one
  against the libraries, so what a page shows compiles: run it after changing either.
- `docs.css`, `docs.js`: the docs' look and their search, contents, theme switch and the SDK's language switch.
- `book/`: the book's chapters (Markdown, with the same tags in `<figure>` blocks), the reader's CSS and script, and
  the EPUB's CSS.

## Building

The docs are built inside Uplink (https://github.com/Satellite-im/Uplink), where this repository is the submodule
`docs-src`, since the build reads the app's icons, design tokens and example plugins:

    git clone --recurse-submodules https://github.com/Satellite-im/Uplink
    cd Uplink
    node tool/build-docs.mjs          # the docs, into site/docs
    node tool/build-docs.mjs --check  # whether site/docs is what this makes
    node tool/build-book.mjs          # the book's reader and EPUB, into site/docs/the_book

A change to the app that changes what a page says belongs in the same change as that page: commit here, push, then
commit the new `docs-src` pointer in Uplink.

Licensed under the GNU AGPL v3 (`LICENSE`), as Uplink is.
