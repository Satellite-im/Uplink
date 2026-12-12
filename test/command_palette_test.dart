import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/keys.dart';
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/net/packet.dart' show Envelope;
import 'package:ghost_messaging/net/tunnel/tunnel.dart';
import 'package:ghost_messaging/plugins/registry.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/store_build.dart';
import 'package:ghost_messaging/ui/circles/circle_screen.dart';
import 'package:ghost_messaging/ui/command_palette.dart';
import 'package:ghost_messaging/ui/compose.dart';
import 'package:ghost_messaging/ui/contacts.dart';
import 'package:ghost_messaging/ui/conversations.dart';
import 'package:ghost_messaging/ui/feedback_screen.dart';
import 'package:ghost_messaging/ui/shell.dart';
import 'package:ghost_messaging/ui/thread.dart';
import 'package:ghost_messaging/ui/tor_chip.dart';
import 'package:ghost_messaging/voice/friend_calls.dart';
import 'package:ghost_messaging/voice/voice.dart' show SpaceKind, VoiceChannel;
import 'package:ghost_messaging/vpn/vpn.dart';
import 'package:glacier/glacier.dart';

import 'support/list_harness.dart';
import 'support/space_call_harness.dart' show SpaceHarness;

// The command palette (lib/ui/command_palette.dart; Matt, 2026-12-11: "I think adding the command pallete is good
// either way"): the quick switcher's field, grown to go anywhere in the app and run what the app can do. What it
// lists with nothing typed and with something typed, that each kind of row does what the app's own row, button or key
// for it does, and that the rows a device or a moment has no use for are not there.

final _circle = Circle(
  seed: '7' * 64,
  owner: '',
  manifest: CircleManifest(owner: '', version: 1, name: 'OnlyGhosts', hue: 'indigo', icon: 'sparkles', spaces: [
    CircleSpace(seed: '7a' * 32, name: 'General', kind: SpaceKind.text),
    CircleSpace(seed: '7b' * 32, name: 'Plans', kind: SpaceKind.text),
  ]),
);

/// Nine conversations, the newest first: a number unread, a friend by username, two names with "an" in them, a group.
List<Map<String, Object?>> _phone() => [
      ListPhone.conversation(1, '+15550100', 'Call me when you land', name: 'Dad', minutes: 1),
      ListPhone.conversation(2, '+15550101', 'See you at eight', name: 'Mina', minutes: 2, unread: true),
      ListPhone.conversation(3, '@maya', 'Lunch tomorrow?', name: 'Maya Chen', minutes: 3),
      ListPhone.conversation(4, '+15550104', 'The keys are under the mat', name: 'Joanna Reyes', minutes: 4),
      ListPhone.conversation(5, '+15550105', 'ok', name: 'Anna Park', minutes: 5),
      {
        ...ListPhone.conversation(6, '+15550106', 'Who is bringing the tent?', minutes: 6),
        'people': [ListPhone.person('+15550106', 'Sam Hill'), ListPhone.person('+15550107', 'Riley Fox')],
      },
      ListPhone.conversation(7, '+15550108', 'Thanks!', name: 'Priya Shah', minutes: 7),
      ListPhone.conversation(8, '+15550109', 'Happy birthday', name: 'Jo Park', minutes: 8),
      ListPhone.conversation(9, '+15550110', 'Your parcel is at the depot, don’t forget it', name: 'Parcel Desk', minutes: 9),
    ];

/// Friends by username as the app keeps them.
class _Kept implements BuddiesPort {
  _Kept(this.list);
  final List<Buddy> list;
  @override
  Future<({String id, String key})> me() async => (id: 'me', key: 'k');
  @override
  String? get username => 'matt';
  @override
  String get displayName => 'Matt';
  @override
  String get bio => '';
  @override
  Future<({String id, String key})?> whois(String username) async => null;
  @override
  Future<void> keep(String json) async {}
  @override
  Future<String> kept() async => jsonEncode([for (final b in list) b.toJson()]);
  @override
  Future<bool> send(String id, Envelope envelope, {bool sealed = true}) async => true;
  @override
  Stream<({String from, Envelope envelope})> get received => const Stream.empty();
  @override
  Stream<({String from, Envelope envelope})> get greetings => const Stream.empty();
}

/// Calls that write down who was rung and reach nobody.
class _Calls extends FriendCalls {
  final rung = <String>[];
  @override
  Future<bool> call(Buddy buddy, {bool video = false, Future<void> Function(VoiceChannel c, bool video)? join}) async {
    rung.add('${buddy.username} ${video ? 'video' : 'voice'}');
    return false;
  }
}

/// A VPN that is only its switch.
class _Vpn extends Vpn {
  _Vpn({required bool offered}) : super(offered: offered);
  final asked = <String>[];
  bool _on = false;
  @override
  bool get on => _on;
  @override
  bool get wanted => _on;
  @override
  Future<void> turnOn() async {
    asked.add('on');
    _on = true;
  }

  @override
  Future<void> turnOff({VpnError? problem}) async {
    asked.add('off');
    _on = false;
  }
}

final _primary = Platform.isMacOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;

Finder _inPalette(Finder what) => find.descendant(of: find.byKey(const ValueKey('quick-switcher')), matching: what);

/// The palette's row that reads [words].
Finder _row(String words) => find.ancestor(of: _inPalette(find.text(words, findRichText: true)), matching: find.byType(GlacierPressable));

CommandPaletteState get _palette => CommandPalette.live!;

/// Tor's row, where this machine's test run found a core with Tor in it (as test/hide_from_relay_test.dart allows for).
List<String> get _tor => [if (TorChip.offered()) 'Turn Tor on'];
List<String> _labels(String group) => [for (final r in _palette.rows) if (r.command.group == group) r.command.label];
PaletteRow? _one(String id) => _palette.rows.where((r) => r.id == id).firstOrNull;

void main() {
  late PluginRegistry shipped;
  late ListPhone phone;
  late Vpn vpnWas;
  late _Calls calls;

  setUp(() {
    shipped = PluginRegistry.instance;
    PluginRegistry.instance = PluginRegistry(const []);
    vpnWas = Vpn.instance;
    Vpn.instance = _Vpn(offered: false);
    calls = _Calls();
    FriendCalls.instance = calls;
  });

  tearDown(() async {
    PluginRegistry.instance = shipped;
    Vpn.instance = vpnWas;
    FriendCalls.instance = FriendCalls();
    Buddies.instance = null;
    StoreBuild.testAs(null);
    Words.instance.setForTest('en', const {});
    await Circles.instance.clear();
    openCircleSpaceSeed.value = null;
  });

  /// The app's frame on a computer's window, with the phone's nine conversations, a circle of two spaces, and two
  /// friends by username: Maya, written to already, and Kevin, not yet.
  Future<AppShellState> open(WidgetTester tester, {TextDirection? direction, TokenSheet? sheet, Size size = const Size(1100, 760)}) async {
    phone = ListPhone(_phone())
      ..contacts.addAll([
        {'address': '+15550100', 'name': 'Dad', 'photo': null, 'label': 'Mobile'},
        {'address': '+15550199', 'name': 'Danielle Moss', 'photo': null, 'label': 'Mobile'},
      ])
      ..install();
    final buddies = Buddies(_Kept(const [
      Buddy(username: 'maya', id: 'a', key: 'k', name: 'Maya Chen'),
      Buddy(username: 'kev', id: 'b', key: 'k', name: 'Kevin Wu'),
    ]));
    await tester.runAsync(buddies.start);
    Buddies.instance = buddies;
    Circles.instance.join(_circle);
    await pumpScreen(tester, sheet ?? await loadSheet(tester), const AppShell(), AppState(), size: size, platform: 'desktop', direction: direction);
    await settle(tester);
    return AppShellState.live!;
  }

  Future<void> type(WidgetTester tester, String words) async {
    await tester.enterText(_inPalette(find.byType(EditableText)), words);
    // The phone's contacts are asked a moment after the typing stops.
    await settle(tester);
  }

  Future<void> choose(WidgetTester tester, String id) async {
    expect(_one(id), isNotNull, reason: 'no row $id among ${[for (final r in _palette.rows) r.id]}');
    _palette.choose(id);
    await settle(tester);
  }

  testWidgets('its keys open it; with nothing typed: the newest conversations, what can be done, then the places', (tester) async {
    final shell = await open(tester);
    expect(shell.paletteOpen, isFalse);
    expect(_palette.rows, isEmpty, reason: 'nothing is listed while it is put away');
    await tester.sendKeyDownEvent(_primary);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(_primary);
    await settle(tester);
    expect(shell.paletteOpen, isTrue);
    // The headings as the kit draws them; the list builds only the rows in its window, so the lower ones are read
    // from the rows.
    expect(_inPalette(find.text('RECENT')), findsOneWidget);

    expect(_labels('Recent'), ['Dad', 'Mina', 'Maya Chen', 'Joanna Reyes', 'Anna Park', 'Sam, Riley', 'Priya Shah'], reason: 'the newest ${CommandPalette.recentMost}');
    expect(_one('c:2')!.command.detail, 'Unread');
    expect(_one('c:1')!.command.detail, isNull);
    expect(_one('c:6')!.icon, Lucide.users, reason: 'a group');

    // What can be done: nothing of a conversation's (none is open), no call's, and only what this device has.
    expect(_labels('Do'), ['New message', 'Mark all read', 'Share feedback', ..._tor]);
    final read = _one('do:mark-read')!.command;
    expect([read.detail, read.shortcut, read.disabled], ['1 unread', Keys.instance.of(KeyCommand.markRead)!.label, false]);

    expect(_labels('Go to'), ['Start something new', 'Messages', 'Contacts', 'Archive', 'Spaces', 'Wallet', 'Settings', 'Plugins', 'Keyboard shortcuts']);
    expect(_one('go:contacts')!.command.shortcut, Keys.instance.of(KeyCommand.contacts)!.label);
    expect(_one('go:wallet')!.command.shortcut, isNull);
    // The groups in that order, each whole.
    final groups = <String?>[];
    for (final m in matchCommands([for (final r in _palette.rows) r.command], '')) {
      if (groups.isEmpty || groups.last != m.item.group) groups.add(m.item.group);
    }
    expect(groups, ['Recent', 'Do', 'Go to']);

    // Escape puts it away, and nothing is listed again.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(shell.paletteOpen, isFalse);
    expect(_palette.rows, isEmpty);
  });

  testWidgets('typed: people, circles, spaces, friends and contacts by name, a name that starts with it first; then what answers among the rest', (tester) async {
    final shell = await open(tester);
    shell.quickSwitch();
    await settle(tester);

    // "an": Anna starts with it, Joanna and Danielle hold it; nobody is listed for the heading's own "and".
    await type(tester, 'an');
    final drawn = [for (final m in matchCommands([for (final r in _palette.rows) r.command], 'an')) if (m.item.group == 'People and circles') m.item.label];
    expect(drawn, ['Anna Park', 'Joanna Reyes', 'Plans', 'Danielle Moss']);
    expect(_inPalette(find.text('PEOPLE AND CIRCLES')), findsOneWidget);
    expect(_one('c:1'), isNull, reason: 'Dad has no "an" in him');
    expect(_one('space:${'7b' * 32}')!.command.detail, 'OnlyGhosts', reason: 'a circle\'s space says where it is');
    expect(_one('person:+15550199')!.command.detail, 'Contacts');

    // A circle by its name, and its spaces with it; a friend not yet written to by their name or username.
    await type(tester, 'only');
    expect(_labels('People and circles'), ['OnlyGhosts', 'General', 'Plans']);
    expect(_one('circle:${_circle.seed}')!.command.detail, 'Circle');
    await type(tester, 'kev');
    expect(_labels('People and circles'), ['Kevin Wu']);
    expect(_one('person:@kev')!.command.detail, '@kev');
    // Someone written to already is their conversation, once: not the friend or the contact again.
    await type(tester, 'maya');
    expect([for (final r in _palette.rows) r.id], ['c:3']);
    await type(tester, 'dad');
    expect([for (final r in _palette.rows) if (r.command.group == 'People and circles') r.id], ['c:1']);
    // A group by one of its people; anyone by their number.
    await type(tester, 'riley');
    expect([for (final r in _palette.rows) r.id], ['c:6']);
    await type(tester, '0108');
    expect([for (final r in _palette.rows) r.id], ['c:7']);

    // Settings' pages by name, each under Go to and said to be Settings'; the places keep their own rows.
    await type(tester, 'secur');
    expect(_one('settings:security')!.command.label, 'Security');
    expect(_one('settings:security')!.command.detail, 'Settings');
    await type(tester, 'shortcuts');
    expect([for (final r in _palette.rows) r.id], ['go:shortcuts'], reason: 'the place, with its keys, not Settings\' page for it again');
    // The commands that are a key's alone, once asked for by name, with the keys each is on.
    await type(tester, 'conversation');
    expect(_labels('Do'), ['Next conversation', 'Previous conversation']);
    expect(_one('key:nextChat')!.command.shortcut, Keys.instance.of(KeyCommand.nextChat)!.label);
    await type(tester, 'zzzz');
    expect(_palette.rows, isEmpty);
    expect(_inPalette(find.text('Nothing found')), findsOneWidget);
  });

  testWidgets('typed: in messages, the conversations whose newest message says it, as the list\'s own search finds them', (tester) async {
    final shell = await open(tester);
    shell.quickSwitch();
    await settle(tester);
    await type(tester, 'eight');
    final hit = _one('m:2')!.command;
    expect([hit.label, hit.detail, hit.group], ['See you at eight', 'Mina', 'In messages']);
    expect(_inPalette(find.text('IN MESSAGES')), findsOneWidget);
    // A straight apostrophe finds a curly one, as the list's search does, and the kit keeps the row.
    await type(tester, "don't");
    expect(_one('m:9')!.command.label, 'Your parcel is at the depot, don’t forget it');
    expect(matchCommands([for (final r in _palette.rows) r.command], "don't").map((m) => m.item.id), ['m:9']);
    // One letter looks through no messages.
    await type(tester, 'o');
    expect(_palette.rows.where((r) => r.id.startsWith('m:')), isEmpty);
    // Chosen, it opens its conversation.
    await type(tester, 'tent');
    await choose(tester, 'm:6');
    expect(shell.thread, 6);
    expect(shell.paletteOpen, isFalse);

    expect(ConversationsScreen.live!.saying('  PARCEL '), hasLength(1));
    expect(ConversationsScreen.live!.saying('priya'), isEmpty, reason: 'a name is not a message');
    // A hit far into a long message is brought into sight.
    const long = 'We landed an hour late and the bags took forever, so we will be at yours closer to nine than eight';
    expect(CommandPaletteState.around(long, 'nine'), '…yours closer to nine than eight');
    expect(CommandPaletteState.around('Short\nand  sweet', 'sweet'), 'Short and sweet');
  });

  testWidgets('Enter runs the row the cursor is on, and a press runs the row pressed', (tester) async {
    final shell = await open(tester);
    shell.quickSwitch();
    await settle(tester);
    await type(tester, 'mina');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(shell.paletteOpen, isFalse);
    expect(shell.thread, 2);
    expect(find.byType(ThreadScreen), findsOneWidget);

    shell.quickSwitch();
    await settle(tester);
    expect(_inPalette(find.byType(EditableText)), findsOneWidget);
    expect(tester.widget<EditableText>(_inPalette(find.byType(EditableText))).controller.text, '', reason: 'opened again, nothing is typed');
    await type(tester, 'contacts');
    await tester.tap(_row('Contacts'));
    await settle(tester);
    expect(shell.paletteOpen, isFalse);
    expect(find.byType(ContactsScreen), findsOneWidget);
  });

  testWidgets('each kind of row does what the app does for it', (tester) async {
    final shell = await open(tester);
    Future<void> up([String? typed]) async {
      shell.quickSwitch();
      await settle(tester);
      if (typed != null) await type(tester, typed);
    }

    // A conversation, a circle, a circle's space.
    await up();
    await choose(tester, 'c:4');
    expect(shell.thread, 4);
    await up('only');
    await choose(tester, 'circle:${_circle.seed}');
    expect(shell.openCircleSeed, _circle.seed);
    await up('plans');
    await choose(tester, 'space:${'7b' * 32}');
    expect(openCircleSpaceSeed.value, '7b' * 32);
    shell.leaveCircle();
    await settle(tester);

    // A friend and a contact with no conversation yet: the conversation with them is asked for and opened.
    await up('kevin');
    await choose(tester, 'person:@kev');
    expect(phone.threads, ['@kev']);
    expect(shell.thread, 901);
    await up('danielle');
    await choose(tester, 'person:+15550199');
    expect(phone.threads, ['@kev', '+15550199']);
    expect(shell.thread, 902);

    // The places, and Settings' pages by the ids `settings` takes.
    await up();
    await choose(tester, 'go:contacts');
    expect(find.byType(ContactsScreen), findsOneWidget);
    await up();
    await choose(tester, 'go:archive');
    expect(find.byWidgetPredicate((w) => w is ConversationsScreen && w.archived), findsOneWidget);
    await up('priv');
    await choose(tester, 'settings:privacy');
    expect(shell.settingsOpen, isTrue);
    expect(shell.settingsSection.value, 'privacy');
    await up();
    await choose(tester, 'go:shortcuts');
    expect(shell.settingsSection.value, 'shortcuts');
    // A command by its row is its keys' command: Close the page closes Settings.
    await up('close');
    await choose(tester, 'key:closePage');
    expect(shell.settingsOpen, isFalse);
    await up();
    await choose(tester, 'go:messages');

    // What can be done.
    await up();
    await choose(tester, 'do:new-message');
    expect(find.byType(ComposeScreen), findsOneWidget);
    await up();
    await choose(tester, 'do:mark-read');
    expect(phone.asked, contains('markRead 2'));
    await up();
    final read = _one('do:mark-read')!.command;
    expect([read.detail, read.disabled], [null, true], reason: 'with nothing unread it is listed, and not run');
    await choose(tester, 'do:feedback');
    expect(find.byType(FeedbackScreen), findsOneWidget);
  });

  testWidgets('the conversation open: its friend rung, and it archived or muted; none of it with nothing open', (tester) async {
    final shell = await open(tester);
    shell.quickSwitch();
    await settle(tester);
    expect(_palette.rows.map((r) => r.id).where((id) => const {'do:call', 'do:video-call', 'do:archive', 'do:mute'}.contains(id)), isEmpty);
    await choose(tester, 'c:3');

    // Maya, a friend by username: a voice and a video call, as her conversation's own buttons ring her.
    shell.quickSwitch();
    await settle(tester);
    expect(_labels('Do'), ['New message', 'Mark all read', 'Share feedback', 'Call Maya Chen', 'Video call Maya Chen', 'Archive Maya Chen', 'Mute Maya Chen', ..._tor]);
    await choose(tester, 'do:call');
    shell.quickSwitch();
    await settle(tester);
    await choose(tester, 'do:video-call');
    expect(calls.rung, ['maya voice', 'maya video']);

    // Muted, then its row says Unmute; archived, it is asked of the phone.
    shell.quickSwitch();
    await settle(tester);
    await choose(tester, 'do:mute');
    expect(phone.asked, contains('muted 3 true'));
    shell.quickSwitch();
    await settle(tester);
    expect(_one('do:mute')!.command.label, 'Unmute Maya Chen');
    await choose(tester, 'do:archive');
    expect(phone.asked, contains('archive 3 true'));

    // A number, on the phone itself: its dialler, and no video call. A group: no call at all.
    shell.openThread(1, const [Person(address: '+15550100', name: 'Dad')]);
    await settle(tester);
    shell.quickSwitch();
    await settle(tester);
    expect([_one('do:call')!.command.label, _one('do:call')!.icon, _one('do:video-call')], ['Call Dad', Lucide.phone, null]);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    shell.openThread(6, const []);
    await settle(tester);
    shell.quickSwitch();
    await settle(tester);
    expect([_one('do:call'), _one('do:video-call')], [null, null]);
    expect(_one('do:archive')!.command.label, 'Archive Sam, Riley');
  });

  testWidgets('Tor and the VPN are listed only where this device has them, each naming what it changes to', (tester) async {
    addTearDown(() async {
      await Tunnel.instance.resetForTest();
      Tunnel.torStarter = null;
      Tunnel.relayHostForTest = null;
    });
    final shell = await open(tester);
    shell.quickSwitch();
    await settle(tester);
    expect(_one('do:vpn'), isNull, reason: 'no VPN on this device');
    // Tor is in the build where the core has it: this machine's test run may have found one that does.
    expect(_one('do:tor') != null, TorChip.offered(), reason: 'Tor only in a build with Tor in it');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);

    // A build with Tor in it, and a device with the VPN.
    final proxy = await tester.runAsync(() => ServerSocket.bind(InternetAddress.loopbackIPv4, 0));
    addTearDown(() => proxy!.close());
    Tunnel.torStarter = () async => (port: proxy!.port, core: null);
    Tunnel.relayHostForTest = () => 'gogho.st';
    final vpn = _Vpn(offered: true);
    Vpn.instance = vpn;
    shell.quickSwitch();
    await settle(tester);
    expect([_one('do:tor')!.command.label, _one('do:vpn')!.command.label], ['Turn Tor on', 'Turn the VPN on']);
    expect(_one('do:tor')!.icon, Lucide.onion);

    await tester.runAsync(() async {
      _palette.choose('do:tor');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settle(tester);
    expect(Tunnel.instance.way, TunnelWay.tor);
    shell.quickSwitch();
    await settle(tester);
    expect(_one('do:tor')!.command.label, 'Turn Tor off');
    await choose(tester, 'do:vpn');
    expect(vpn.asked, ['on']);
    shell.quickSwitch();
    await settle(tester);
    expect(_one('do:vpn')!.command.label, 'Turn the VPN off');
    await choose(tester, 'do:vpn');
    expect(vpn.asked, ['on', 'off']);
    shell.quickSwitch();
    await settle(tester);
    await tester.runAsync(() async {
      _palette.choose('do:tor');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await settle(tester);
    expect(Tunnel.instance.way, TunnelWay.off);
  });

  testWidgets('the App Store build has no Wallet row; a call\'s commands are there only in a call', (tester) async {
    StoreBuild.testAs(true);
    final shell = await open(tester);
    shell.quickSwitch();
    await settle(tester);
    expect(_one('go:wallet'), isNull);
    expect(_one('go:contacts'), isNotNull);
    expect(_palette.rows.where((r) => const {'key:toggleMute', 'key:toggleDeafen', 'key:leaveCall', 'key:miniWindow'}.contains(r.id)), isEmpty, reason: 'not in a call');
  });

  test('a command\'s row is named as Settings › Keyboard shortcuts names it', () {
    for (final c in KeyCommand.values) {
      expect(keyCommandLabel(c), c.label, reason: c.name);
    }
    expect(KeyCommand.quickSwitch.label, 'Command palette');
    expect(KeyCommand.quickSwitch.hint, contains('run a command'));
  });

  for (final direction in TextDirection.values) {
    testWidgets('drawn ${direction.name}: a row\'s icon at the line\'s start, its keys at the line\'s end', (tester) async {
      final shell = await open(tester, direction: direction);
      shell.quickSwitch();
      await settle(tester);
      // Typed, so the row is in the list's window.
      await type(tester, 'mark all');
      final row = _row('Mark all read');
      expect(row, findsOneWidget);
      final icon = tester.getCenter(find.descendant(of: row, matching: find.byType(AppIcon))).dx;
      final words = tester.getCenter(find.descendant(of: row, matching: find.text('Mark all read', findRichText: true))).dx;
      final keys = tester.getCenter(find.descendant(of: row, matching: find.byType(GlacierKbd))).dx;
      final detail = tester.getCenter(find.descendant(of: row, matching: find.text('1 unread'))).dx;
      if (direction == TextDirection.ltr) {
        expect([icon < words, words < detail, detail < keys], [true, true, true], reason: 'icon $icon, words $words, detail $detail, keys $keys');
      } else {
        expect([icon > words, words > detail, detail > keys], [true, true, true], reason: 'icon $icon, words $words, detail $detail, keys $keys');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('pictures with real fonts: nothing typed, a name typed, dark, and right to left (test/shots/command-palette-*)', (tester) async {
    final h = await SpaceHarness.load(tester);
    Future<void> shot(String name, {String? typed, bool dark = false, TextDirection? direction}) async {
      phone = ListPhone(_phone())..install();
      Circles.instance.join(_circle);
      final app = AppState()..setTheme(dark ? 'dark' : 'light');
      await pumpScreen(tester, h.sheet, KeyedSubtree(key: ValueKey(name), child: const AppShell()), app, size: const Size(1280, 800), platform: 'desktop', direction: direction);
      await settle(tester);
      AppShellState.live!.openThread(3, const [Person(address: '@maya', name: 'Maya Chen')]);
      await settle(tester);
      AppShellState.live!.quickSwitch();
      await settle(tester);
      if (typed != null) await type(tester, typed);
      await tester.pump(const Duration(milliseconds: 500));
      if (autoUpdateGoldenFiles) await expectLater(find.byType(WidgetsApp), matchesGoldenFile('shots/command-palette-$name.png'));
      await Circles.instance.clear();
    }

    final buddies = Buddies(_Kept(const [Buddy(username: 'maya', id: 'a', key: 'k', name: 'Maya Chen'), Buddy(username: 'kev', id: 'b', key: 'k', name: 'Kevin Wu')]));
    await tester.runAsync(buddies.start);
    Buddies.instance = buddies;
    await shot('empty-light');
    await shot('typed-light', typed: 'ma');
    await shot('typed-dark', typed: 'an', dark: true);
    await shot('empty-rtl-light', direction: TextDirection.rtl);
  });
}
