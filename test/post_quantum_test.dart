import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/ui/post_quantum.dart';

import 'support/direct_world.dart' show PlainCarrier;
import 'support/list_harness.dart';

/// Settings › Encryption method (lib/ui/post_quantum.dart, docs/POST_QUANTUM.md; Matt, 2026-12-05: "Design it and
/// offer it in settings as an encryption method explain the extra cost"). How sealing changes with the choice is in
/// test/forward_secrecy_test.dart's "post-quantum" group.
void main() {
  // Matt, 2026-12-05: "Yes make it the default" (0.13.18).
  test('post-quantum until Standard is chosen; the choice is kept on the device and reaches forward secrecy', () async {
    final app = AppState();
    await Net.instance.start(app, carriers: [PlainCarrier('hub')]);
    expect(Net.instance.postQuantum, isTrue, reason: 'the default, nothing chosen');
    expect(app.choice(Net.postQuantumName, ''), '');
    expect(encryptionMethodSummary(), 'Post-quantum');
    final fs = Net.instance.board?.fs;
    if (fs != null) expect(fs.wantsPq, isTrue);
    Net.instance.setPostQuantum(false);
    expect([Net.instance.postQuantum, app.choice(Net.postQuantumName, ''), encryptionMethodSummary()], [false, 'off', 'Standard']);
    if (fs != null) expect(fs.wantsPq, isFalse);
    Net.instance.setPostQuantum(true);
    expect([Net.instance.postQuantum, app.choice(Net.postQuantumName, ''), encryptionMethodSummary()], [true, 'on', 'Post-quantum']);
    if (fs != null) expect(fs.wantsPq, isTrue);
    await Net.instance.shutdown();
  });

  test('a device set to Standard before keeps it; one that never chose is post-quantum', () async {
    expect([Net.postQuantumIn(''), Net.postQuantumIn('on'), Net.postQuantumIn('off')], [true, true, false]);
    final standard = AppState()..keep(Net.postQuantumName, 'off');
    await Net.instance.start(standard, carriers: [PlainCarrier('hub')]);
    expect([Net.instance.postQuantum, encryptionMethodSummary()], [false, 'Standard']);
    final fs = Net.instance.board?.fs;
    if (fs != null) expect(fs.wantsPq, isFalse);
    await Net.instance.shutdown();
  });

  testWidgets('the page offers both methods, says what post-quantum costs and covers, and a press chooses', (tester) async {
    final app = AppState();
    await tester.runAsync(() => Net.instance.start(app, carriers: [PlainCarrier('hub')]));
    final sheet = await loadSheet(tester);
    await pumpScreen(tester, sheet, ListView(children: encryptionMethodPage()), app, size: const Size(412, 2400));
    for (final key in ['pq-standard', 'pq-on', 'pq-cost-size', 'pq-cost-key', 'pq-cost-data', 'pq-covers']) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    expect(find.textContaining(RegExp(r'^What post-quantum costs$', caseSensitive: false)), findsOneWidget, reason: 'drawn in capitals');
    expect(find.textContaining('0.5 KB to 2.7 KB'), findsOneWidget, reason: 'the measured size, said plainly');
    expect(find.textContaining('1.6 KB key once a day'), findsOneWidget);
    expect(find.textContaining('220 KB more data a day'), findsOneWidget);
    bool checked(String key) => _hasCheck(tester, key);
    expect([checked('pq-standard'), checked('pq-on')], [false, true], reason: 'post-quantum is the default');
    expect(find.textContaining('Post-quantum is the default.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('pq-standard')));
    await settle(tester);
    expect(Net.instance.postQuantum, isFalse);
    expect([checked('pq-standard'), checked('pq-on')], [true, false]);

    await tester.tap(find.byKey(const ValueKey('pq-on')));
    await settle(tester);
    expect(Net.instance.postQuantum, isTrue);
    expect([checked('pq-standard'), checked('pq-on')], [false, true]);
    await tester.pump(const Duration(seconds: 5));
    await tester.runAsync(Net.instance.shutdown);
  });
}

/// Whether the row keyed [key] draws its check mark.
bool _hasCheck(WidgetTester tester, String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byWidgetPredicate((w) => w is AppIcon && w.icon == Lucide.check)).evaluate().isNotEmpty;
