# The code quality report

CI reads the app and its fourteen parts with each language's own tools, puts what they said in one report, and compares it
with the run before. It shows as better or worse on the run's page, and as a badge for each repository.

- [`tool/ci/messaging-quality.yml`](../tool/ci/messaging-quality.yml) runs the tools. It is the source of glyph's
  `.github/workflows/messaging-quality.yml`: copy it there whole.
- [`tool/ci/quality_report.dart`](../tool/ci/quality_report.dart) reads what they said and makes the report. It needs only
  the Dart SDK. Its tests are [`test/quality_report_test.dart`](../test/quality_report_test.dart).
- [`tool/ci/quality/`](../tool/ci/quality) pins the tools and holds the small scripts the workflow runs.

It runs when a release is pushed to glyph's `main`, or by hand. Nothing leaves GitHub: there is no account, no upload and no
key but the run's own.

## What is measured

| | What it counts | With |
| --- | --- | --- |
| **Warnings** | What each language's own analyzer says. | `dart analyze` with the app's `analysis_options.yaml`; clippy; `go vet` and staticcheck; oxlint (its "correctness" rules) for JavaScript and TypeScript; cppcheck; shellcheck (warnings and up) |
| **Unformatted** | Go and Rust files their formatter would change. | gofmt, rustfmt |
| **Untranslated** | Phrases of `app_en.arb` with no translation, for each language. 47 phrases missing in 27 languages is 1,269. | the files themselves |
| **Unused files** | Dart files nothing imports, or only tests. A file with a `main` is started, not imported. | the files' own imports |
| Unused names | Public Dart classes, functions, methods and fields nothing refers to, tests included. | dart_code_linter |
| Only tests use | The same, where a test is the only thing that does. | dart_code_linter, without the tests |
| Copied lines | Lines in a block of eight or more (100 tokens) that is somewhere else too. Each line counts once. | jscpd |
| Tangled | Functions with more than 40 ways through them (cyclomatic complexity). | dart_code_linter, lizard |
| Long | Functions of more than 150 lines. | the same |
| Big files | Files of more than 1,500 lines. | the files themselves |
| Silenced | Comments that turn an analyzer off for a line or a file. | the files themselves |
| TODOs | TODO, FIXME, HACK and XXX in comments. | the files themselves |

**Bold** ones turn a run red; see below.

Tests, examples and one-off artwork are read by the analyzers but are not measured for length, copies or names. Code that
someone else wrote (`third_party/`, `vendor/`, rnnoise, signalsmith, wireguardkit) or that a tool made is not read at all.
The lists are at the top of `quality_report.dart`, each in one place.

### Memory errors in the C code are only counted

The runs, their logs and files and the results branch can be read by anyone, and a read or a write out of bounds may be a way
in to people's apps until a release has the fix. So of what cppcheck says, the report has **how many each repository has**, and
not the file, the line, the rule or the words. They are in Warnings like the rest, and more of them turns a run red.

Everything cppcheck says is kept back so but what is known not to be about memory: what it says of speed, and the rules in
`_notMemory` in `quality_report.dart`. A rule nobody has looked at yet is kept back. The cut is made on the machine cppcheck ran
on, before anything is uploaded.

To see them, on your own computer (`brew install cppcheck`):

```
cppcheck --quiet --enable=warning,performance,portability --inline-suppr --suppress=missingIncludeSystem --suppress=missingInclude $(dart tool/ci/quality_report.dart files c)
```

Don't write what it finds in a commit's message, an issue or a comment in the code before the release that mends it is out. A
`cppcheck-suppress` comment is listed among the silenced warnings, with its file and line.

### What is left out, and why

- **Dart formatting.** 1,870 of 2,157 files differ from `dart format`, at any line width: the Dart here is laid out by hand.
  Counting it would say the same thing every time.
- **Files meant to be the same** (each helper's `guard.go` and `seal.go`, the app's and the relay's automod) are not counted as
  copied: `sidecar/tool/same.sh` and `test/automod_test.dart` hold them so.
- **Names of the Glacier kit and the icons** nothing here uses: they are for other apps too.
- **Two rules that found no mistakes here**: oxlint's `no-unused-expressions` (it found only `el.offsetWidth;`, which asks the
  browser to lay out) and staticcheck's ST1005 (it wants an error to begin with a small letter; the helpers' are read by people).
- **What a test holds already**: `test/source_guards_test.dart`, and `test/l10n_test.dart`, which lets a language be up to
  5% behind so that a new phrase doesn't hold a build up. This report counts those phrases.
- **Kotlin, Swift, Python and Solidity** have no analyzer here yet. Their functions, copies and size are measured.

## What turns a run red

Each repository is held to **the fewest it has had** of the four in bold, not to a fixed number. The code starts where it is.

- More than that is worse: the run is red, and so is that repository's badge, until it is put right. It stays red on the next
  run too, so a number can't creep up by being red once.
- Fewer moves the bar down.
- A changed tool, rule or way of counting starts again from that day's numbers. The report says so.
- A tool that didn't run makes the repositories it covers "unknown", never clean. What they are held to stays. The run is red
  for it, and the rest of the report is still made.

The other eight are judgements. A long function can be right, so they are shown with their change and turn nothing red.

When the new number is meant:

```
gh workflow run messaging-quality.yml --repo InfamousVague/glyph -f accept=true
```

takes that run's numbers for the ones to hold to.

## Where the results are

On the run's page, and on glyph's results branch, `ci-status` (a trial's on `ci-status-trial`):

- `status/<repository>/quality.json`, for the badge: `{repo, check, state, says, commit, at, run}`, and
  `note`, the other three it is held to.
- `quality/README.md`, the run's page again. A run's own page is only shown to people signed in to GitHub.
- `quality/latest.json`, everything (but for memory errors, above): each finding with its file and line, the numbers, what each repository is held to (`bar`).
  The next run is compared with it. Deleting it starts afresh.
- `quality/history.jsonl`, each run's numbers in a line.

A part's commit is found by its folder: glyph's `messaging/relay` is the same tree as the commit it was archived from.

## Changing it

- **A tool's version**: Dart's in `tool/ci/quality/pubspec.yaml` (then `dart pub get`), oxlint and jscpd in `package.json` (then
  `npm install --package-lock-only`), lizard in `requirements.txt` with its hash, the others at the top of the workflow. Any
  of them starts the comparison afresh.
- **Flutter, Rust and Go** are the ones the app is built with. Move them on when the build's are.
- **How something is counted**: move `recipe` on by one in `quality_report.dart`.
- **Trying a change**: push to glyph's branch `ci-quality-trial`.
- **The report alone, here**: download a run's `raw-*` artifacts into a folder `raw`, then
  `dart tool/ci/quality_report.dart report --raw raw --out out --summary summary.md`.
