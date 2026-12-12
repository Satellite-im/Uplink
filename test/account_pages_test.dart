import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account.dart';
import 'package:ghost_messaging/kit/settings_kit.dart' show SettingRow;
import 'package:ghost_messaging/me/me.dart' show Me;
import 'package:ghost_messaging/sms.dart' show Sms;
import 'package:ghost_messaging/ui/account_screens.dart';
import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';

import 'account_flow_test.dart' show Device, FakeTexts;
import 'support/space_call_harness.dart';

/// The account's own pages (lib/ui/account_screens.dart) as a person goes through them: signing in by username and
/// password (with a texted code where the account has a verified number), by the recovery words, choosing a password
/// for an account whose words found no backup, changing or first setting a password, and seeing the words again. Each
/// is the real [Account] against the relay's own accounts and handles in this process (account_flow_test.dart's
/// [Device]); what is typed is checked before anything is asked of the relay, and what the relay says is shown.
void main() {
  late FakeTexts texts;
  late Handles handles;
  late Accounts accounts;

  setUp(() {
    texts = FakeTexts();
    handles = Handles(texts: texts)..load();
    accounts = Accounts(handles: handles);
  });
  // The next to ask for it makes the app's own again.
  tearDown(() => Account.instance = null);

  const password = 'correct horse battery';

  /// Maya's account, made on her phone ([on], or one of its own) with [password]; a verified number on it where [number].
  Future<(Device, AccountDraft)> made(WidgetTester tester, {bool number = false, Device? on}) async {
    late Device phone;
    late AccountDraft draft;
    await tester.runAsync(() async {
      phone = on ?? Device(accounts, handles, hasFriends: true);
      await phone.claim('maya');
      draft = phone.account.draft();
      await phone.account.create(draft, password);
      if (number) {
        await handles.said(phone.connection, {'dir': 'text', 'p': 'phone', 'handle': '+14155550100'});
        await handles.said(phone.connection, {'dir': 'code', 'p': 'phone', 'handle': '+14155550100', 'code': texts.sent['+14155550100']});
      }
    });
    return (phone, draft);
  }

  /// Lets what a press started run (the password stretched away from this isolate, the relay answering) until [done],
  /// drawing as it goes. Stretching a password takes seconds, more with the whole suite running beside it, so the
  /// limit is a minute of waiting: it is there only so a page that never gets there fails rather than hangs.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 3000 && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
  }

  bool shown(String words) => find.text(words).evaluate().isNotEmpty;

  /// A section's title, as it is drawn: in capitals.
  bool section(String title) => shown(title.toUpperCase());

  /// The [i]th field on the page, in the order drawn.
  Future<void> type(WidgetTester tester, int i, String text) async {
    await tester.enterText(find.byType(EditableText).at(i), text);
    await tester.pump();
  }

  /// The page's button: the last of [label] on it (the first is the page's title, where the two are the same).
  Future<void> press(WidgetTester tester, String label) async {
    final button = find.text(label).last;
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
  }

  /// The relay's accounts keep what changed a few seconds after it changed: let that happen before the test ends.
  Future<void> relaySaves(WidgetTester tester) => tester.pump(const Duration(seconds: 6));

  testWidgets('by username: what is missing is said before the relay is asked, a wrong password after, and the right one makes this device the account', (tester) async {
    final h = await SpaceHarness.load(tester);
    final (phone, draft) = await made(tester);
    final fresh = Device(accounts, handles);
    Account.instance = fresh.account;
    await h.shoot(tester, const SignInScreen(), 'account-pages-sign-in', dir: '../build/test-shots');

    await press(tester, 'Sign in');
    expect(find.text('That isn\'t a username.'), findsOneWidget);
    await type(tester, 0, ' @Maya ');
    await press(tester, 'Sign in');
    expect(find.text('Type your password.'), findsOneWidget);

    await type(tester, 1, 'wrong password');
    await press(tester, 'Sign in');
    await until(tester, () => shown('That password isn\'t right.'));
    expect(find.text('Signing in…'), findsNothing, reason: 'the button is back once the relay has answered');

    await type(tester, 0, 'nobody');
    await type(tester, 1, password);
    await press(tester, 'Sign in');
    await until(tester, () => find.textContaining('No account has that username').evaluate().isNotEmpty);
    expect(fresh.restarts, 0);

    await type(tester, 0, 'maya');
    await press(tester, 'Sign in');
    await until(tester, () => fresh.restarts == 1);
    expect(fresh.keys.id, phone.keys.id, reason: 'the account\'s identity in place of the fresh one');
    expect(fresh.account.address, draft.address);
    expect(fresh.applied!.username, 'maya');
    await relaySaves(tester);
  });

  testWidgets('an account with a verified number: its number and a code texted to it are asked for, and the code is needed', (tester) async {
    final h = await SpaceHarness.load(tester);
    final (phone, _) = await made(tester, number: true);
    final fresh = Device(accounts, handles);
    Account.instance = fresh.account;
    await h.shoot(tester, const SignInScreen(username: 'maya'), 'account-pages-sign-in-code', dir: '../build/test-shots');
    await type(tester, 1, password);
    await press(tester, 'Sign in');
    await until(tester, () => section('Your number'));
    expect(fresh.restarts, 0);
    expect(find.byType(EditableText), findsNWidgets(3), reason: 'no place for a code before one is sent');

    await type(tester, 2, '(415) 555-0100');
    await press(tester, 'Text me a code');
    await until(tester, () => shown('Text me another code'));
    final code = texts.sent['+14155550100'];
    expect(code, isNotNull, reason: 'texted to the account\'s own number');
    await press(tester, 'Sign in');
    expect(find.text('Type the code from the text.'), findsOneWidget);
    await type(tester, 3, code!);
    await press(tester, 'Sign in');
    await until(tester, () => fresh.restarts == 1);
    expect(fresh.keys.id, phone.keys.id);
    await relaySaves(tester);
  });

  testWidgets('by the recovery words: a word that isn\'t one, or too few, said before anything is asked; the words alone sign in', (tester) async {
    final h = await SpaceHarness.load(tester);
    final (phone, draft) = await made(tester, number: true);
    final fresh = Device(accounts, handles);
    Account.instance = fresh.account;
    await h.shoot(tester, const SignInScreen(), 'account-pages-sign-in-words', dir: '../build/test-shots');
    await tester.tap(find.text('Recovery words'));
    await tester.pump();

    await type(tester, 0, [...draft.words.take(11), 'xyzzy'].join(' '));
    await press(tester, 'Sign in');
    expect(find.text('"xyzzy" isn\'t one of the recovery words. Check its spelling.'), findsOneWidget);
    await type(tester, 0, draft.words.take(11).join(' '));
    await press(tester, 'Sign in');
    expect(find.text('That is 11 words. There are 12.'), findsOneWidget);

    // As a person types them: capitals, and more than one space between.
    await type(tester, 0, '  ${draft.words.map((w) => w.toUpperCase()).join('   ')} ');
    await press(tester, 'Sign in');
    await until(tester, () => fresh.restarts == 1);
    expect(fresh.keys.id, phone.keys.id, reason: 'no number or code asked: the words are the account');
    await relaySaves(tester);
  });

  testWidgets('words whose account has no backup on the relay: a password is chosen, at least ten characters, and keeps one again', (tester) async {
    final h = await SpaceHarness.load(tester);
    final fresh = Device(accounts, handles);
    // Words that make an account, never kept on this relay.
    final draft = Device(accounts, handles).account.draft();
    Account.instance = fresh.account;
    await h.shoot(tester, const SignInScreen(words: true), 'account-pages-sign-in-no-backup', dir: '../build/test-shots');
    await type(tester, 0, draft.words.join(' '));
    await press(tester, 'Sign in');
    await until(tester, () => section('Choose a password'));
    expect(fresh.restarts, 0);

    await type(tester, 0, 'short');
    await press(tester, 'Sign in');
    await until(tester, () => shown('A password is at least $minPassword characters.'));
    await type(tester, 0, 'a new password for it');
    await press(tester, 'Sign in');
    await until(tester, () => fresh.restarts == 1);
    expect(fresh.account.address, draft.address);
    expect(accounts.accountOf(fresh.keys.id), draft.address.toLowerCase(), reason: 'listed on the relay under the account');
    await relaySaves(tester);
  });

  testWidgets('a device that can\'t start itself again says how to, once signed in', (tester) async {
    final h = await SpaceHarness.load(tester);
    await made(tester);
    final stuck = _Stuck(accounts, handles);
    Account.instance = stuck.account;
    await h.shoot(tester, const SignInScreen(username: 'maya'), 'account-pages-sign-in-stuck', dir: '../build/test-shots');
    await type(tester, 1, password);
    await press(tester, 'Sign in');
    await until(tester, () => shown('Open Uplink again'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(stuck.restarts, 1);
    expect(find.textContaining('open it again to finish'), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    await relaySaves(tester);
  });

  testWidgets('changing the password: each mistake said, the one now needed, and the new one signs in elsewhere', (tester) async {
    final h = await SpaceHarness.load(tester);
    final (phone, draft) = await made(tester);
    Account.instance = phone.account;
    await h.shoot(tester, const _Host(ChangePasswordScreen()), 'account-pages-change-password', dir: '../build/test-shots');
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(section('Your password now'), isTrue);

    await type(tester, 1, 'too short');
    await press(tester, 'Change password');
    expect(find.text('A password is at least $minPassword characters.'), findsOneWidget);
    await type(tester, 1, 'a better password');
    await type(tester, 2, 'a better passw0rd');
    await press(tester, 'Change password');
    expect(find.text('The two new passwords are not the same.'), findsOneWidget);

    await type(tester, 0, 'not the password');
    await type(tester, 2, 'a better password');
    await press(tester, 'Change password');
    await until(tester, () => shown('That password isn\'t right.'));

    await type(tester, 0, password);
    await press(tester, 'Change password');
    await until(tester, () => find.byType(ChangePasswordScreen).evaluate().isEmpty);
    expect(find.text('Password changed'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget, reason: 'back where it was opened from');

    final elsewhere = Device(accounts, handles);
    final restore = (await tester.runAsync(() => elsewhere.account.signInWithPassword('maya', 'a better password')))!;
    expect(restore.address, draft.address);
    await tester.runAsync(() => expectLater(Device(accounts, handles).account.signInWithPassword('maya', password), throwsA(isA<AccountError>())));
    await relaySaves(tester);
  });

  testWidgets('an account made with no password: a first one is set, with nothing to type before it', (tester) async {
    final h = await SpaceHarness.load(tester);
    final phone = Device(accounts, handles, hasFriends: true);
    await tester.runAsync(() async {
      await phone.claim('maya');
      await phone.account.createWithoutPassword(phone.account.draft());
    });
    Account.instance = phone.account;
    await h.shoot(tester, const _Host(ChangePasswordScreen()), 'account-pages-set-password', dir: '../build/test-shots');
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Set a password'), findsWidgets);
    expect(section('Your password now'), isFalse);
    expect(find.byType(EditableText), findsNWidgets(2));

    await type(tester, 0, password);
    await type(tester, 1, password);
    await press(tester, 'Set password');
    await until(tester, () => find.byType(ChangePasswordScreen).evaluate().isEmpty);
    expect(find.text('Password set'), findsOneWidget);
    expect(phone.account.noPasswordYet, isFalse);
    await relaySaves(tester);
  });

  testWidgets('the recovery words again: behind the password, each in its place once it is typed', (tester) async {
    final h = await SpaceHarness.load(tester);
    final (phone, draft) = await made(tester);
    Account.instance = phone.account;
    await h.shoot(tester, const ShowWordsScreen(), 'account-pages-show-words', dir: '../build/test-shots');
    expect(find.text(draft.words.first), findsNothing);
    await type(tester, 0, 'not the password');
    await press(tester, 'Show my words');
    await until(tester, () => shown('That password isn\'t right.'));
    expect(find.text(draft.words.first), findsNothing);

    await type(tester, 0, password);
    await press(tester, 'Show my words');
    await until(tester, () => section('Your recovery words'));
    for (final w in draft.words.toSet()) {
      expect(find.text(w), findsWidgets);
    }
    expect(find.text('12'), findsOneWidget, reason: 'numbered, so they are written down in order');
    await relaySaves(tester);
  });

  testWidgets('the recovery words of an account with no password yet are shown at once, the reminder to see them gone', (tester) async {
    final h = await SpaceHarness.load(tester);
    final phone = Device(accounts, handles, hasFriends: true);
    final draft = phone.account.draft();
    await tester.runAsync(() async {
      await phone.claim('maya');
      await phone.account.createWithoutPassword(draft);
    });
    Account.instance = phone.account;
    await h.shoot(tester, const ShowWordsScreen(), 'account-pages-words-no-password', dir: '../build/test-shots');
    await until(tester, () => section('Your recovery words'));
    expect(find.byType(EditableText), findsNothing, reason: 'there is no password to ask for');
    expect(find.text(draft.words.last), findsWidgets);
    await relaySaves(tester);
  });

  /// [page] opened from another, so one that closes itself when it is done goes back to it.
  Future<SpaceHarness> opened(WidgetTester tester, Widget page, String name) async {
    final h = await SpaceHarness.load(tester);
    await h.shoot(tester, _Host(page), 'account-pages-$name', dir: '../build/test-shots');
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    return h;
  }

  /// Everything from here to the test's end as a page in a browser, which keeps no words and no password key.
  void inBrowser() {
    Sms.browser = true;
    Sms.standalone = true;
    addTearDown(() {
      Sms.browser = false;
      Sms.standalone = false;
    });
  }

  /// Another device signed in to Maya's account by its password.
  Future<Device> another(WidgetTester tester) async {
    final d = Device(accounts, handles);
    await tester.runAsync(() async => d.account.finish(await d.account.signInWithPassword('maya', password)));
    return d;
  }

  testWidgets('the devices: this one first with nothing to press, another removed from the account', (tester) async {
    final (phone, draft) = await made(tester);
    final laptop = await another(tester);
    Account.instance = phone.account;
    await opened(tester, const DevicesScreen(), 'devices');
    expect(find.byType(EditableText), findsNothing, reason: 'this device has the words: no password asked');
    await until(tester, () => shown('This device'));
    expect(find.text('Last seen today'), findsOneWidget);
    // And on the page, before anything is pressed.
    expect(find.descendant(of: find.byKey(const ValueKey('devices-lost')), matching: find.textContaining('Removing it is not enough')), findsOneWidget);
    final names = [for (final r in tester.widgetList<SettingRow>(find.byType(SettingRow))) r.label];
    expect(names, hasLength(2));
    expect(names.first, phone.deviceName);

    await press(tester, phone.deviceName);
    expect(find.textContaining('from your account?'), findsNothing, reason: 'not itself');
    await press(tester, names.last);
    await tester.pump(const Duration(milliseconds: 500));
    // As it is removed, what removing does not do is said (the audit of 2026-12-12: the account's keys stay the same).
    expect(find.text('Remove ${names.last} from your account? If it was lost or stolen, or you don\'t trust it, removing it is not enough: also start over with new keys.'), findsOneWidget);
    await press(tester, 'Remove');
    await until(tester, () => find.text('Last seen today').evaluate().isEmpty);
    expect(find.text('This device'), findsOneWidget);
    expect((await tester.runAsync(phone.account.devices))!.single.here, isTrue);
    await tester.runAsync(laptop.account.check);
    expect(laptop.account.signedIn && !laptop.account.removedHere, isFalse, reason: 'and the laptop hears of it');
    expect(phone.account.address, draft.address);
    await relaySaves(tester);
  });

  testWidgets('the devices, the relay not answering: what it says, not an empty list', (tester) async {
    final phone = _Deaf(accounts, handles);
    await made(tester, on: phone);
    phone.deaf = true;
    Account.instance = phone.account;
    await opened(tester, const DevicesScreen(), 'devices-deaf');
    await until(tester, () => shown('The relay is having a rest.'));
    expect(find.text('Asking the relay server…'), findsNothing);
    await relaySaves(tester);
  });

  testWidgets('the devices in a browser: behind the password, which then removes one too', (tester) async {
    final (phone, _) = await made(tester);
    inBrowser();
    final page = await another(tester);
    Account.instance = page.account;
    await opened(tester, const DevicesScreen(), 'devices-browser');
    expect(section('Your password first'), isTrue);
    expect(shown('This device'), isFalse);
    await type(tester, 0, 'not the password');
    await press(tester, 'Show my devices');
    await until(tester, () => shown('That password isn\'t right.'));
    expect(shown('This device'), isFalse);

    await type(tester, 0, password);
    await press(tester, 'Show my devices');
    await until(tester, () => shown('This device'));
    expect(find.byType(EditableText), findsNothing);
    await press(tester, [for (final r in tester.widgetList<SettingRow>(find.byType(SettingRow))) r.label].last);
    await tester.pump(const Duration(milliseconds: 500));
    await press(tester, 'Remove');
    await until(tester, () => find.byType(SettingRow).evaluate().length == 1);
    expect(accounts.accountOf(phone.keys.id), isNotNull, reason: 'the same identity: the account still has it through the page');
    expect(page.secrets.keys, [Me.mineSecret], reason: 'and the page still keeps nothing that opens the account');
    await relaySaves(tester);
  });

  testWidgets('the backup brought up to date from a browser: a wrong password said, then the new friend in the backup', (tester) async {
    await made(tester);
    inBrowser();
    final page = await another(tester);
    Account.instance = page.account;
    await opened(tester, const UpdateBackupScreen(), 'update-backup');
    await type(tester, 0, 'not the password');
    await press(tester, 'Update my backup');
    await until(tester, () => shown('That password isn\'t right.'));
    expect(find.text('Sealing…'), findsNothing);

    await type(tester, 0, password);
    await press(tester, 'Update my backup');
    await until(tester, () => find.byType(UpdateBackupScreen).evaluate().isEmpty);
    expect(find.text('Backup up to date'), findsOneWidget);
    await relaySaves(tester);
  });

  testWidgets('a backup that can\'t be put together with the one kept is left as it is, and said', (tester) async {
    await made(tester);
    inBrowser();
    final page = _Garbled(accounts, handles);
    await tester.runAsync(() async => page.account.finish(await page.account.signInWithPassword('maya', password)));
    page.garbled = true;
    Account.instance = page.account;
    await opened(tester, const UpdateBackupScreen(), 'update-backup-garbled');
    await type(tester, 0, password);
    await press(tester, 'Update my backup');
    await until(tester, () => shown('The backup could not be sealed just now. Try again in a while.'));
    expect(page.puts, 0, reason: 'nothing written over the backup that could not be read');
    await relaySaves(tester);
  });

  testWidgets('an account this relay doesn\'t hold, listed here again from the device', (tester) async {
    final (phone, _) = await made(tester);
    // Another relay, which has never heard of the account.
    final otherHandles = Handles(texts: FakeTexts())..load();
    final otherAccounts = Accounts(handles: otherHandles);
    phone
      ..relayAccounts = otherAccounts
      ..handles = otherHandles;
    otherHandles.came(phone.connection, (_) {}, key: phone.keys.public);
    await tester.runAsync(phone.account.check);
    expect(phone.account.unknownHere, isTrue);
    Account.instance = phone.account;
    await opened(tester, const ListHereAgainScreen(), 'list-here');
    expect(find.byType(EditableText), findsNothing);
    expect(shown(shortAddress(phone.account.address!)), isTrue);
    await press(tester, 'List this device');
    await until(tester, () => find.byType(ListHereAgainScreen).evaluate().isEmpty);
    expect(find.text('This device is listed under your account again'), findsOneWidget);
    expect(phone.account.unknownHere, isFalse);
    expect(otherAccounts.accountOf(phone.keys.id), phone.account.address!.toLowerCase());
    await relaySaves(tester);
  });

  testWidgets('listed here again from a browser: the password first, and the relay\'s own words where it won\'t', (tester) async {
    await made(tester);
    inBrowser();
    final page = await another(tester);
    Account.instance = page.account;
    await opened(tester, const ListHereAgainScreen(), 'list-here-browser');
    expect(section('Your password first'), isTrue);
    await press(tester, 'List this browser');
    await until(tester, () => shown('That password isn\'t right.'));
    await type(tester, 0, password);
    await press(tester, 'List this browser');
    await until(tester, () => find.byType(ListHereAgainScreen).evaluate().isEmpty);
    expect(find.text('This browser is listed under your account again'), findsOneWidget);
    await relaySaves(tester);
  });
}

/// A device whose relay, once [deaf], won't say which devices are listed.
class _Deaf extends Device {
  _Deaf(super.relayAccounts, super.handles);
  bool deaf = false;
  @override
  Future<Map<String, dynamic>> ask(Map<String, Object?> what) async => deaf && what['dir'] == 'acct-devices' ? throw AccountError('The relay is having a rest.') : super.ask(what);
}

/// A device whose relay hands it, once [garbled], a backup that its words don't open; [puts] is how often it was given
/// another to keep since.
class _Garbled extends Device {
  _Garbled(super.relayAccounts, super.handles);
  bool garbled = false;
  int puts = 0;
  @override
  Future<Map<String, dynamic>> ask(Map<String, Object?> what) async {
    if (garbled && what['dir'] == 'acct-put') puts++;
    final m = await super.ask(what);
    return garbled && what['dir'] == 'acct-seed' ? {...m, 'blob': 'not a backup'} : m;
  }
}

/// A device that can't start itself again (an iPhone, a computer that can't open itself): the person is to.
class _Stuck extends Device {
  _Stuck(super.relayAccounts, super.handles);
  @override
  Future<bool> restart() async {
    restarts++;
    return false;
  }
}

/// Where a page is opened from, so a page that closes itself when it is done has somewhere to go back to.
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
