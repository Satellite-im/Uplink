/// Settings › E2E & Unit Tests, in developer mode (Matt, 2026-12-11: "as you're writing them I want to maintain a section
/// in the app when developer is enabled that says "E2E & Unit Tests" and it shows the status of every test in segmented
/// progress bars"). The last run of each suite, bundled with the build (lib/dev/test_status.dart, written by
/// tool/test_status.dart): a summary of each, then each suite's areas, every area a bar with a mark for each of its
/// tests in the colour of what came of it. An area opens to its files, each with a bar of its own, and a file to its
/// tests, the failing ones first.
///
/// Test names, file paths and areas are data: drawn as they are, never translated, each kept to its own direction where
/// the app is drawn right to left. The bars are drawn from the reading direction's start, mirrored there.
///
/// CI's newest results are asked for as the page first opens, and again from its row under the last runs (Matt,
/// 2026-12-11: "wire this to a CI so it keeps itself current and deploy when done"); each suite says whether it is
/// CI's or the one shipped with this build, and the commit it was of. In a browser, this build's alone
/// ([TestStatusStore.asksCi]).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../dev/test_status.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_icons.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import 'common.dart';
import 'settings.dart' show SettingsModel;

/// The section's colour, which the pages it opens keep (settings_panes.dart).
const testStatusHue = 'green';

/// The line under the section in Settings' list: what is failing and what passed, across both suites, once the results
/// have been read.
String testStatusSummary(SettingsModel m) {
  final status = (TestStatusStore.instance..load()).status;
  if (status == null) return '';
  final suites = [?status.e2e, ?status.unit];
  if (suites.isEmpty) return 'Not run yet'.t;
  final failed = suites.fold(0, (n, s) => n + s.tally.failed), passed = suites.fold(0, (n, s) => n + s.tally.passed);
  return [if (failed > 0) '{n} failed'.tf({'n': failed}), '{n} passed'.tf({'n': passed})].join(' · ');
}

/// The page's cards: the last runs, then the end-to-end suite's areas and the unit tests'. Each is drawn again once the
/// results are read.
List<Widget> testStatusPane(BuildContext context, SettingsModel m) {
  final store = TestStatusStore.instance
    ..load()
    ..checkOnce();
  return [
    PaneLive(listenable: store, cards: () => _lastRuns(store)),
    PaneLive(listenable: store, cards: () => _suiteCard(store.status?.e2e, 'End-to-end tests')),
    PaneLive(listenable: store, cards: () => _suiteCard(store.status?.unit, 'Unit tests')),
  ];
}

Widget _lastRuns(TestStatusStore store) {
  final status = store.status;
  if (status == null) return const SizedBox.shrink();
  return PaneSection(
    title: 'Last runs',
    footer: const Tr('The last run of each suite, by CI or as shipped with this build: a phone or a computer can\'t run them. Every mark on a bar is one test.'),
    children: [
      _SuiteRow(key: const ValueKey('test-suite-e2e'), name: 'End-to-end tests'.t, suite: status.e2e),
      _SuiteRow(key: const ValueKey('test-suite-unit'), name: 'Unit tests'.t, suite: status.unit),
      if (TestStatusStore.asksCi) _CiRow(key: const ValueKey('test-ci-check'), store: store),
    ],
  );
}

/// CI asked again for its newest results, and what came of asking last: when, or why there was nothing.
class _CiRow extends StatelessWidget implements PaneRow {
  const _CiRow({super.key, required this.store});
  final TestStatusStore store;

  @override
  Widget build(BuildContext context) {
    final last = store.lastCheck;
    final said = store.checking
        ? 'Checking…'.t
        : switch (last?.answer) {
            null => null,
            CiAnswer.read => 'Checked {time}'.tf({'time': ownWords(messageWhen(last!.at))}),
            CiAnswer.unreachable => 'Couldn\'t reach CI'.t,
            CiAnswer.unreadable => 'CI\'s results couldn\'t be read'.t,
          };
    return SettingRow(
      icon: AppIcon(Lucide.refreshCw, size: 18),
      label: 'Check CI for newer results',
      hint: said == null ? null : Text(said),
      disabled: store.checking,
      onPress: store.checking ? null : () => unawaited(store.check()),
    );
  }
}

Widget _suiteCard(TestSuite? suite, String title) {
  if (suite == null || suite.areas.isEmpty) return const SizedBox.shrink();
  return PaneSection(
    title: title,
    children: [
      for (final area in suite.areas)
        _BarRow(
          key: ValueKey('test-area-${suite.id}-${area.name}'),
          name: area.name,
          tally: area.tally,
          onPress: (context) => push<void>(context, (_) => TestAreaPage(suite: suite, area: area)),
        ),
    ],
  );
}

/// How long something took: minutes, seconds, or milliseconds under a second.
String testTook(int ms) {
  if (ms >= 60000) return '{n} min'.tf({'n': (ms / 60000).round()});
  if (ms >= 1000) return '{n} seconds'.tf({'n': ms >= 10000 ? (ms / 1000).round() : (ms / 1000).toStringAsFixed(1)});
  return '{ms} ms'.tf({'ms': ms});
}

/// [tally]'s three counts in words, for a screen reader: what a bar says.
String tallyWords(TestTally tally, {String between = ' · '}) => [
      '{n} passed'.tf({'n': tally.passed}),
      '{n} failed'.tf({'n': tally.failed}),
      '{n} skipped'.tf({'n': tally.skipped}),
    ].join(between);

/// Each outcome's colour: the colours that mean something whatever the look (lib/kit/semantic_colors.dart).
Color outcomeColor(Tokens t, TestOutcome o) => switch (o) {
      TestOutcome.passed => t.online,
      TestOutcome.failed => t.danger,
      TestOutcome.skipped => t.warn,
    };

/// A run's counts as a line, the failed and the skipped in their colours: what passed of the whole, then what didn't.
class _Counts extends StatelessWidget {
  const _Counts({required this.tally});
  final TestTally tally;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = pageText(t, t.fontSize('sm'), color: t.color('app-ink-2')).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final parts = [
      ('{n} passed'.tf({'n': tally.passed}), null),
      if (tally.failed > 0) ('{n} failed'.tf({'n': tally.failed}), t.danger),
      if (tally.skipped > 0) ('{n} skipped'.tf({'n': tally.skipped}), t.warn),
    ];
    return Text.rich(
      TextSpan(children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0) const TextSpan(text: ' · '),
          TextSpan(text: parts[i].$1, style: parts[i].$2 == null ? null : TextStyle(color: parts[i].$2, fontWeight: t.weight('medium'))),
        ],
      ]),
      style: style,
    );
  }
}

/// One suite in the summary: its name, what passed of how many, its bar, and its counts, then the version, commit,
/// time and length of the run; or that it has not been run.
class _SuiteRow extends StatelessWidget implements PaneRow {
  const _SuiteRow({super.key, required this.name, required this.suite});
  final String name;
  final TestSuite? suite;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = suite;
    final sm = pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'));
    final head = Row(children: [
      Expanded(child: Text(name, style: pageText(t, t.fontSize('md'), weight: 'medium'))),
      if (s != null) ...[SizedBox(width: t.space(3)), _ofAll(t, s.tally)],
    ]);
    if (s == null) {
      return SettingRowBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [head, SizedBox(height: t.lenOf('0.15rem')), Text('Not run yet'.t, style: sm)]));
    }
    final commit = s.dirty ? '{commit} with changes not committed'.tf({'commit': s.commit}) : s.commit;
    return SettingRowBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head,
        SizedBox(height: t.space(2)),
        TestBar(tally: s.tally, height: t.lenOf('0.625rem')),
        SizedBox(height: t.space(2)),
        _Counts(tally: s.tally),
        SizedBox(height: t.lenOf('0.15rem')),
        // Each piece kept to its own direction, so where the app reads right to left a time's "PM" stays beside it and
        // the minutes' number beside their word.
        // Where they came from first: CI's newest, or the file this build shipped with.
        Text(
          [
            s.source == TestSource.ci ? 'Run by CI'.t : 'Shipped with this build'.t,
            if (s.version.isNotEmpty) 'Uplink ${s.version}',
            if (s.commit.isNotEmpty) commit,
            messageWhen(s.at),
            testTook(s.ms),
          ].map(ownWords).join(' · '),
          style: sm,
        ),
      ]),
    );
  }
}

/// "183 / 186": how many passed of all, at a row's end; left to right in every language, as a fraction is written.
Widget _ofAll(Tokens t, TestTally tally) => Text(
      '${tally.passed} / ${tally.total}',
      textDirection: TextDirection.ltr,
      style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3')).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
    );

/// An area or a file: its name, what passed of how many, its bar, and what failed or was skipped where any did. Pressed,
/// it opens what is in it.
class _BarRow extends StatelessWidget implements PaneRow {
  const _BarRow({super.key, required this.name, required this.tally, this.mono = false, this.onPress});

  /// Data: an area's name or a file's, drawn as it is.
  final String name;
  final TestTally tally;
  final bool mono;
  final void Function(BuildContext context)? onPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final gap = t.space(3);
    final body = Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: Text(ownWords(name), maxLines: 2, overflow: TextOverflow.ellipsis, style: pageText(t, mono ? t.fontSize('sm') : t.fontSize('md'), weight: 'medium', mono: mono))),
            SizedBox(width: gap),
            _ofAll(t, tally),
          ]),
          SizedBox(height: t.space(2)),
          TestBar(tally: tally),
          if (tally.failed > 0 || tally.skipped > 0) ...[SizedBox(height: t.space(1)), _Counts(tally: tally)],
        ]),
      ),
      if (onPress != null) ...[SizedBox(width: gap), ExcludeSemantics(child: SettingsIcon(SettingsGlyph.chevronRight, size: 18, color: t.color('app-ink-4')))],
    ]);
    if (onPress == null) return Padding(padding: EdgeInsets.all(gap), child: body);
    return GlacierPressable(
      onPressed: () => onPress!(context),
      builder: (context, state) => GlacierFocusRing(
        visible: state.focused,
        radius: t.radius('sm'),
        offset: -3,
        child: ColoredBox(color: state.pressed ? t.color('app-paper-3') : const Color(0x00000000), child: Padding(padding: EdgeInsets.all(gap), child: body)),
      ),
    );
  }
}

/// A run's tests as a bar: a mark for each, in the order they ran, in the colour of what came of it, from the reading
/// direction's start. Drawn by one painter, never a widget a test: the unit suite is five thousand.
class TestBar extends StatelessWidget {
  const TestBar({super.key, required this.tally, this.height});
  final TestTally tally;

  /// Its thickness; 0.5rem where not given.
  final double? height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: tallyWords(tally, between: ', '),
      child: SizedBox(
        height: height ?? t.lenOf('0.5rem'),
        width: double.infinity,
        child: CustomPaint(
          painter: TestBarPainter(
            outcomes: tally.outcomes,
            passed: outcomeColor(t, TestOutcome.passed),
            failed: outcomeColor(t, TestOutcome.failed),
            skipped: outcomeColor(t, TestOutcome.skipped),
            track: t.color('app-paper-3'),
            mirrored: Directionality.of(context) == TextDirection.rtl,
          ),
        ),
      ),
    );
  }
}

/// Draws [outcomes] as marks along a rounded track. Where each mark has room, the marks are set apart by a hairline of
/// the track; where there are too many for that (an area of a thousand tests on a phone), a run of one outcome is drawn
/// as one, and a failure is never thinner than [minFailure], so one among a thousand still shows.
class TestBarPainter extends CustomPainter {
  TestBarPainter({required this.outcomes, required this.passed, required this.failed, required this.skipped, required this.track, this.mirrored = false});
  final List<TestOutcome> outcomes;
  final Color passed, failed, skipped, track;

  /// Drawn from the right, where the page reads right to left.
  final bool mirrored;

  static const minFailure = 2.0;

  /// Each mark's place in a bar of [size] and its outcome, in the order drawn.
  List<(Rect, TestOutcome)> marks(Size size) {
    final n = outcomes.length;
    if (n == 0 || size.width <= 0) return const [];
    final w = size.width, each = w / n;
    final gap = each >= 3 ? 1.0 : (each >= 1.5 ? 0.5 : 0.0);
    final out = <(Rect, TestOutcome)>[];
    void add(double from, double to, TestOutcome o) {
      from = from.clamp(0, w);
      to = to.clamp(0, w);
      out.add((mirrored ? Rect.fromLTRB(w - to, 0, w - from, size.height) : Rect.fromLTRB(from, 0, to, size.height), o));
    }

    if (gap > 0) {
      for (var i = 0; i < n; i++) {
        add(i * each, (i + 1) * each - (i == n - 1 ? 0 : gap), outcomes[i]);
      }
      return out;
    }
    for (var i = 0; i < n;) {
      var j = i + 1;
      while (j < n && outcomes[j] == outcomes[i]) {
        j++;
      }
      add(i * each, j * each, outcomes[i]);
      i = j;
    }
    for (var i = 0; i < n; i++) {
      if (outcomes[i] != TestOutcome.failed || each >= minFailure) continue;
      final middle = (i + 0.5) * each;
      add(middle - minFailure / 2, middle + minFailure / 2, TestOutcome.failed);
    }
    return out;
  }

  Color _color(TestOutcome o) => switch (o) {
        TestOutcome.passed => passed,
        TestOutcome.failed => failed,
        TestOutcome.skipped => skipped,
      };

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(whole, Radius.circular(size.height / 2)));
    canvas.drawRect(whole, Paint()..color = track);
    final paint = Paint();
    for (final (rect, outcome) in marks(size)) {
      canvas.drawRect(rect, paint..color = _color(outcome));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(TestBarPainter old) =>
      !identical(old.outcomes, outcomes) || old.passed != passed || old.failed != failed || old.skipped != skipped || old.track != track || old.mirrored != mirrored;
}

/// A page of the section's own, in its colour: [title] (data: an area's name or a file's) over its cards.
class _TestPage extends StatelessWidget {
  const _TestPage({required this.title, required this.cards});
  final String title;
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GlacierScope(
      attrs: const {'hue': testStatusHue},
      child: GhostPage(
        title: title,
        body: ListView(
          padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
          children: [PaneBody(children: cards)],
        ),
      ),
    );
  }
}

/// An area of one suite: its bar, then its files, each with its own, the failing ones first.
class TestAreaPage extends StatelessWidget {
  const TestAreaPage({super.key, required this.suite, required this.area});
  final TestSuite suite;
  final TestArea area;

  @override
  Widget build(BuildContext context) => _TestPage(title: area.name, cards: [
        PaneSection(title: suite.id == 'e2e' ? 'End-to-end tests' : 'Unit tests', children: [_TallyBox(tally: area.tally)]),
        PaneSection(
          title: 'Files',
          children: [
            for (final f in area.files)
              _BarRow(key: ValueKey('test-file-${f.path}'), name: f.name, mono: true, tally: f.tally, onPress: (context) => push<void>(context, (_) => TestFilePage(file: f))),
          ],
        ),
      ]);
}

/// A bar across a page's top, with every count under it.
class _TallyBox extends StatelessWidget implements PaneRow {
  const _TallyBox({required this.tally, this.path});
  final TestTally tally;

  /// Data: the file's path, under its counts.
  final String? path;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SettingRowBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TestBar(tally: tally, height: t.lenOf('0.625rem')),
        SizedBox(height: t.space(2)),
        _Counts(tally: tally),
        if (path != null) ...[SizedBox(height: t.lenOf('0.15rem')), Text(ownWords(path!), style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), mono: true))],
      ]),
    );
  }
}

/// A file's tests: the failing ones first, each with its first error, then the skipped, then those that passed.
class TestFilePage extends StatelessWidget {
  const TestFilePage({super.key, required this.file});
  final TestFile file;

  @override
  Widget build(BuildContext context) {
    List<TestCase> those(TestOutcome o) => [for (final c in file.tests) if (c.outcome == o) c];
    final failed = those(TestOutcome.failed), skipped = those(TestOutcome.skipped), passed = those(TestOutcome.passed);
    return _TestPage(title: file.name, cards: [
      PaneSection(children: [_TallyBox(tally: file.tally, path: file.path)]),
      if (failed.isNotEmpty) PaneSection(title: 'Failed', children: [for (final c in failed) _TestRow(test: c)]),
      if (skipped.isNotEmpty) PaneSection(title: 'Skipped', children: [for (final c in skipped) _TestRow(test: c)]),
      if (passed.isNotEmpty) PaneSection(title: 'Passed', children: [for (final c in passed) _TestRow(test: c)]),
    ]);
  }
}

/// One test: what came of it, its name, how long it took, and a failing one's first error.
class _TestRow extends StatelessWidget implements PaneRow {
  const _TestRow({required this.test});
  final TestCase test;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final gap = t.space(3);
    final color = outcomeColor(t, test.outcome);
    final icon = switch (test.outcome) {
      TestOutcome.passed => Lucide.circleCheck,
      TestOutcome.failed => Lucide.circleX,
      TestOutcome.skipped => Lucide.circleMinus,
    };
    final sm = t.fontSize('sm');
    return Padding(
      padding: EdgeInsets.all(gap),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: EdgeInsets.only(top: t.lenOf('0.1rem')), child: AppIcon(icon, size: 16, color: color)),
        SizedBox(width: gap),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(ownWords(test.name), style: pageText(t, sm, weight: 'medium')),
            if (test.error != null) ...[
              SizedBox(height: t.lenOf('0.2rem')),
              Text(ownWords(test.error!), style: pageText(t, t.fontSize('xs'), color: t.danger, mono: true)),
            ],
          ]),
        ),
        SizedBox(width: gap),
        Text(testTook(test.ms), style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}

