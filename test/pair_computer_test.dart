import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/kit/settings_kit.dart' show Pick;
import 'package:ghost_messaging/sms.dart' show Computer;
import 'package:ghost_messaging/ui/computers.dart';
import 'package:ghost_messaging/ui/handover_screens.dart' show HandoverApproveScreen;

import 'support/space_call_harness.dart';

/// Pairing a computer from the phone (lib/ui/computers.dart's PairComputerScreen): the code scanned, pasted or typed,
/// or offered by a link and not acted on until the person says so; how the two will connect chosen while the computer
/// is looked for; the six digits compared, and "They don't match" ending it; and a pairing walked away from dropped.
/// Android's side is a stand-in on the app's channel answering as MainActivity's desk calls do.
void main() {
  late _Android android;
  late String? clipboard;

  /// The screens with Android's side answering, opened from a page of their own so leaving has somewhere to go.
  Future<void> open(WidgetTester tester, PairComputerScreen page, String name) async {
    final h = await SpaceHarness.load(tester);
    android = _Android();
    clipboard = null;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), android.answer);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => call.method == 'Clipboard.getData' && clipboard != null ? {'text': clipboard} : null);
    await h.shoot(tester, _Host(page), name, dir: '../build/test-shots');
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> press(WidgetTester tester, String label) async {
    final button = find.text(label).last;
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  test('a relay is named by its host, a computer by how it stands', () {
    expect(relayHost('https://relay.example:7843/hub'), 'relay.example:7843');
    expect(relayHost(' wss://r.example/ws '), 'r.example');
    expect(relayHost('not an address'), 'not an address');
    expect(computerLine(const Computer(id: 'a', name: 'Mac', via: 'local')), 'Connected over the local network');
    expect(computerLine(const Computer(id: 'a', name: 'Mac', via: 'relay')), 'Connected through the relay');
    expect(computerLine(const Computer(id: 'a', name: 'Mac')), 'Not seen yet');
    expect(computerLine(Computer(id: 'a', name: 'Mac', seen: DateTime.now().subtract(const Duration(seconds: 30)))), 'Last seen just now');
    expect(computerLine(Computer(id: 'a', name: 'Mac', seen: DateTime.now().subtract(const Duration(minutes: 12)))), 'Last seen 12 minutes ago');
    expect(computerLine(Computer(id: 'a', name: 'Mac', seen: DateTime.now().subtract(const Duration(minutes: 70)))), 'Last seen an hour ago');
    expect(computerLine(Computer(id: 'a', name: 'Mac', seen: DateTime.now().subtract(const Duration(hours: 5)))), 'Last seen 5 hours ago');
    expect(connectionLabel('relay'), 'Relay only');
    expect(connectionLabel('nonsense'), 'Local network, then relay', reason: 'an id not known is the default\'s');
  });

  testWidgets('a code typed in: one that isn\'t a pairing code is said, a good one looks for the computer, the way to connect is chosen, and Cancel drops it', (tester) async {
    await open(tester, const PairComputerScreen(), 'pair-typed');
    expect(find.text('Your texts on your computer'), findsOneWidget);
    // Nothing like a code on the clipboard: a place to type one.
    clipboard = 'hello';
    await press(tester, 'Paste the code instead');
    expect(android.asked('deskBegin'), isEmpty);
    await tester.enterText(find.byType(EditableText), 'GHOSTPAIRX');
    await press(tester, 'Pair with this code');
    expect(find.text('That isn\'t a pairing code.'), findsOneWidget);

    await tester.enterText(find.byType(EditableText), '  GHOSTPAIR1:abc  ');
    await press(tester, 'Pair with this code');
    expect(android.asked('deskBegin').last, {'code': 'GHOSTPAIR1:abc', 'mode': null});
    expect(find.text('Looking for Studio Mac'), findsOneWidget);
    expect(find.text('On this network first, then through the relay (relay.example:7843).'), findsOneWidget);
    expect(find.text('That isn\'t a pairing code.'), findsNothing);

    final relayOnly = find.byWidgetPredicate((w) => w is Pick && w.label == 'Use relay only');
    await tester.ensureVisible(relayOnly);
    await tester.pump();
    await tester.tap(relayOnly);
    await tester.pump();
    expect(android.asked('deskPendingMode').single, {'mode': 'relay'});
    expect(tester.widget<Pick>(relayOnly).checked, isTrue);

    await press(tester, 'Cancel');
    expect(android.asked('deskCancel'), isNotEmpty);
    expect(find.byType(PairComputerScreen), findsNothing);
  });

  testWidgets('a code on the clipboard begins at once: the link form too, whatever its case', (tester) async {
    await open(tester, const PairComputerScreen(), 'pair-pasted');
    clipboard = ' GhostMsg://pair/xyz ';
    await press(tester, 'Paste the code instead');
    expect(android.asked('deskBegin').single!['code'], 'GhostMsg://pair/xyz');
    expect(find.text('Looking for Studio Mac'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing, reason: 'nothing to type');
  });

  testWidgets('the six digits: "They match" says so to Android, the computer is waited for, and paired is said and put away', (tester) async {
    await open(tester, const PairComputerScreen(), 'pair-compare');
    clipboard = 'GHOSTPAIR1:abc';
    await press(tester, 'Paste the code instead');
    // The computer was found and the two agreed a key.
    android.state = {...android.state, 'phase': 'code', 'code': '482913'};
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('Does Studio Mac show the same six digits?'), findsOneWidget);
    expect(find.text('482 913'), findsOneWidget);

    await press(tester, 'They match');
    expect(android.asked('deskConfirm'), hasLength(1));
    expect(find.text('Now say so on the computer'), findsOneWidget);
    expect(find.text('They match'), findsNothing);

    android.state = {...android.state, 'phase': 'done', 'theirs': true};
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('Paired with Studio Mac'), findsOneWidget);
    expect(find.textContaining('by relay only'), findsNothing);
    expect(find.textContaining('by local network, then relay'), findsOneWidget);
    await press(tester, 'Done');
    expect(find.byType(PairComputerScreen), findsNothing);
    expect(android.asked('deskDone'), hasLength(1), reason: 'Android stops showing it as just paired');
    expect(android.asked('deskCancel'), isEmpty);
  });

  testWidgets('"They don\'t match" ends the pairing; Try again starts over', (tester) async {
    await open(tester, const PairComputerScreen(), 'pair-mismatch');
    clipboard = 'GHOSTPAIR1:abc';
    await press(tester, 'Paste the code instead');
    android.state = {...android.state, 'phase': 'code', 'code': '482913'};
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await press(tester, 'They don\'t match');
    expect(android.asked('deskCancel'), hasLength(1));
    expect(android.asked('deskConfirm'), isEmpty);
    expect(find.text('Not paired'), findsOneWidget);
    expect(find.textContaining('The digits were different, so nothing was paired.'), findsOneWidget);

    await press(tester, 'Try again');
    expect(android.asked('deskDone'), hasLength(1));
    expect(android.asked('deskCancel'), hasLength(2));
    expect(find.text('Your texts on your computer'), findsOneWidget);
  });

  testWidgets('the camera: refused is said, left is nothing, and what it read is begun with', (tester) async {
    await open(tester, const PairComputerScreen(), 'pair-scan');
    android.scan = {'denied': true};
    await press(tester, 'Scan the code');
    expect(find.textContaining('The camera was refused.'), findsOneWidget);
    android.scan = {'text': null};
    await press(tester, 'Scan the code');
    expect(android.asked('deskBegin'), isEmpty);
    android.scan = {'text': 'GHOSTPAIR1:scanned'};
    await press(tester, 'Scan the code');
    expect(android.asked('deskBegin').single!['code'], 'GHOSTPAIR1:scanned');
    expect(find.text('Looking for Studio Mac'), findsOneWidget);
  });

  testWidgets('a code a link offered: who it is from first, and nothing begun until the person says so', (tester) async {
    await open(tester, const PairComputerScreen(offered: 'GHOSTPAIR1:linked'), 'pair-offered');
    expect(find.text('Pair with Studio Mac?'), findsOneWidget);
    expect(android.asked('deskPeek').single, {'code': 'GHOSTPAIR1:linked'});
    expect(android.asked('deskBegin'), isEmpty);
    await press(tester, 'Pair with Studio Mac');
    expect(android.asked('deskBegin').single!['code'], 'GHOSTPAIR1:linked');
    expect(find.text('Looking for Studio Mac'), findsOneWidget);

    // Left while it looks: the pairing is dropped, so a code walked away from does nothing.
    Navigator.of(tester.element(find.byType(PairComputerScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PairComputerScreen), findsNothing);
    expect(android.asked('deskCancel'), hasLength(1));
  });

  testWidgets('a link that is no pairing code is said to be none, and the page is at its start', (tester) async {
    await open(tester, const PairComputerScreen(offered: 'GHOSTPAIR1:bad'), 'pair-offered-bad');
    expect(find.text('That link isn\'t an Uplink pairing code.'), findsOneWidget);
    expect(find.text('Your texts on your computer'), findsOneWidget);
    expect(android.asked('deskBegin'), isEmpty);
  });

  testWidgets('"Not now" leaves a code a link offered without a word to Android', (tester) async {
    await open(tester, const PairComputerScreen(offered: 'GHOSTPAIR1:linked'), 'pair-offered-not-now');
    await press(tester, 'Not now');
    expect(find.byType(PairComputerScreen), findsNothing);
    expect(android.asked('deskBegin'), isEmpty);
    expect(android.asked('deskCancel'), isEmpty);
  });

  testWidgets('a new device\'s sign-in code read by the same camera goes to its own page, and nothing is paired', (tester) async {
    await open(tester, const PairComputerScreen(), 'pair-scan-sign-in');
    // One that is no code after all: its page says so, and asks no relay for anything.
    android.scan = {'text': 'GHOSTSIGNIN1:garbled'};
    await press(tester, 'Scan the code');
    expect(find.byType(HandoverApproveScreen), findsOneWidget);
    expect(find.byType(PairComputerScreen), findsNothing, reason: 'in its place: back goes where pairing was opened from');
    expect(android.asked('deskBegin'), isEmpty);
  });

  testWidgets('walked away from while the computer is looked for, or the digits are compared: the pairing is dropped', (tester) async {
    for (final phase in ['waiting', 'code']) {
      await open(tester, const PairComputerScreen(), 'pair-left-$phase');
      clipboard = 'GHOSTPAIR1:abc';
      await press(tester, 'Paste the code instead');
      android.state = {...android.state, 'phase': phase, 'code': '482913'};
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(android.asked('deskCancel'), isEmpty);
      Navigator.of(tester.element(find.byType(PairComputerScreen))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PairComputerScreen), findsNothing);
      expect(android.asked('deskCancel'), hasLength(1), reason: phase);
      expect(android.asked('deskConfirm'), isEmpty);
    }
  });

  testWidgets('what Android says went wrong is said, and where the computer is looked for', (tester) async {
    await open(tester, const PairComputerScreen(), 'pair-failed');
    clipboard = 'GHOSTPAIR1:abc';
    await press(tester, 'Paste the code instead');
    for (final (offered, words) in [
      ('local', 'It is being looked for on this network. Keep the phone and the computer on the same Wi-Fi.'),
      ('relay', 'It is being reached through the relay (relay.example:7843).'),
    ]) {
      android.state = {...android.state, 'offered': offered};
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text(words), findsOneWidget);
    }
    // The way to connect couldn't be changed: said, and the choice stays as it was.
    android.refuses = 'The computer isn\'t there.';
    final relayOnly = find.byWidgetPredicate((w) => w is Pick && w.label == 'Use relay only');
    await tester.ensureVisible(relayOnly);
    await tester.pump();
    await tester.tap(relayOnly);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('The computer isn\'t there.'), findsOneWidget);
    expect(tester.widget<Pick>(relayOnly).checked, isFalse);

    android.state = {...android.state, 'phase': 'failed', 'error': 'The code ran out.'};
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.text('Not paired'), findsOneWidget);
    expect(find.text('The code ran out.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });
}

/// MainActivity's desk calls as the pairing page makes them: where a pairing stands, and each step of it.
class _Android {
  final calls = <MethodCall>[];
  Map<String, Object?> state = {'phase': 'none'};
  Map<String, Object?> scan = {'text': null};

  /// Why the way to connect can't be changed; null where it can.
  String? refuses;

  List<Map<Object?, Object?>?> asked(String method) => [for (final c in calls) if (c.method == method) c.arguments as Map?];

  Future<Object?> answer(MethodCall call) async {
    if (!call.method.startsWith('desk')) return null;
    calls.add(call);
    final args = (call.arguments as Map?) ?? const {};
    switch (call.method) {
      case 'deskState':
        return state;
      case 'deskPeek':
        if (args['code'] == 'GHOSTPAIR1:bad') throw PlatformException(code: 'bad', message: 'not a code');
        return {'name': 'Studio Mac'};
      case 'deskScan':
        return scan;
      case 'deskBegin':
        final code = '${args['code']}';
        if (!code.startsWith('GHOSTPAIR1:') && !code.toLowerCase().startsWith('ghostmsg://pair/')) throw PlatformException(code: 'bad', message: 'That isn\'t a pairing code.');
        state = {'phase': 'waiting', 'name': 'Studio Mac', 'mode': 'both', 'offered': 'both', 'relay': 'https://relay.example:7843/hub'};
        return state;
      case 'deskPendingMode':
        if (refuses != null) throw PlatformException(code: 'gone', message: refuses);
        state = {...state, 'mode': args['mode']};
        return state;
      case 'deskConfirm':
        state = {...state, 'mine': true};
        return null;
      case 'deskCancel':
        state = {'phase': 'none'};
        return null;
    }
    return null;
  }
}

/// Where the page is opened from, so leaving it has somewhere to go back to.
class _Host extends StatelessWidget {
  const _Host(this.page);
  final Widget page;

  @override
  Widget build(BuildContext context) => Center(
        child: GestureDetector(
          onTap: () => Navigator.of(context).push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => page)),
          child: const Text('Open', textDirection: TextDirection.ltr),
        ),
      );
}
