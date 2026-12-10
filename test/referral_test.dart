import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/me/locked_souls.dart';
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/ui/common.dart' show GhostPage;
import 'package:ghost_messaging/ui/referral_page.dart';
import 'package:ghost_messaging/ui/souls.dart';

import 'support/space_call_harness.dart';

/// Locked Stardust and referring a friend (Matt, 2026-12-08: "Make new accounts have the funds locked but in the account
/// so they can't interact with them but can see what they WILL get ...", and "build a refferal system into the app").
/// The relay's side is relay/test/stardust_locks_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null));

  const welcome = {
    'n': 1050,
    'list': [
      {'n': 1000, 'why': 'Welcome to Uplink', 'until': 'grown'},
      {'n': 50, 'why': 'A friend joined Uplink', 'until': 'friend', 'friend': 'kevin'},
    ],
    'age': 30,
    'since': '2026-12-01',
  };

  test('what is locked is read with the count, kept, and cleared when the relay says none', () {
    final me = Me.forTest();
    me.hear({'dir': 'souls', 'n': 0, 'locked': welcome});
    final l = me.locked!;
    expect((l.n, l.grownN, l.friendsN), (1050, 1000, 50));
    expect(l.accountDaysLeft(DateTime.utc(2026, 12, 8, 12)), 23);
    expect(l.phoneDaysLeft(DateTime.utc(2026, 12, 8)), isNull, reason: 'no number yet');
    expect(l.parts.last.friend, 'kevin');
    me.hear({'dir': 'souls', 'n': 1000});
    expect(me.locked, isNull, reason: 'unlocked');
    expect(LockedSouls.from({'n': 0}), isNull);
  });

  testWidgets('the Stardust sheet shows what is locked and what it waits for, and a way to invite friends', (tester) async {
    final h = await SpaceHarness.load(tester);
    Me.instance.seedSouls(0);
    Me.instance.seedLocked(welcome);
    addTearDown(() => Me.instance.seedLocked(null));
    await h.shoot(tester, GhostPage(title: 'Messages', actions: const [SoulsChip()], body: const SizedBox.expand()), 'souls-locked');
    expect(find.text('1,050'), findsOneWidget, reason: 'the chip shows what is locked while there is none of its own');
    expect(find.byKey(const ValueKey('souls-chip-locked')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('souls')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('1,050 stardust locked'), findsOneWidget);
    // A line with an icon each (Matt, 2026-12-10: "more iconography and less text"); the whole of what it waits for is
    // what a screen reader hears.
    expect(find.bySemanticsLabel(RegExp('from your welcome gift: yours to spend or withdraw once your account is 30 days old.*from friends you invited')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('souls-locked-phone')), matching: find.text('Not verified')), findsOneWidget);
    expect(find.byKey(const ValueKey('souls-locked-verify')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('souls-locked-friends')), matching: find.text('50')), findsOneWidget);
    expect(find.byKey(const ValueKey('souls-invite')), findsOneWidget);
    await h.again(tester, 'souls-locked');
  });

  testWidgets('Invite friends: your code to share, a friend\'s code entered, and each friend with what they brought', (tester) async {
    final h = await SpaceHarness.load(tester);
    final asked = <Map>[];
    var standing = <String, dynamic>{
      'dir': 'referral',
      'code': 'K7PQ2MXR',
      'needPhone': false,
      'canClaim': true,
      'friends': [
        {'name': 'kevin', 'at': 0, 'days': 6, 'active': false, 'state': 'waiting', 'earned': 0, 'locked': 50},
        {'name': 'ana', 'at': 0, 'days': 15, 'active': true, 'state': 'confirmed', 'earned': 750, 'locked': 0},
      ],
      'earned': 750,
      'locked': 50,
      'amounts': {'join': 50, 'active': 200, 'phone': 500, 'days': 15, 'within': 90, 'claimDays': 7},
    };
    Me.instance.asking = (what) async {
      asked.add(what);
      if (what['dir'] == 'referral-claim') {
        if (what['code'] == 'NOPE') return {...standing, 'claimed': false, 'err': 'code'};
        standing = {...standing, 'canClaim': false, 'by': 'maya'};
        return {...standing, 'claimed': true};
      }
      return standing;
    };
    addTearDown(() => Me.instance.asking = null);
    await h.shoot(tester, const ReferralPage(), 'referral');
    expect(find.text('K7PQ2MXR'), findsOneWidget);
    expect(find.text('Joined, active 6 of 15 days, number not verified yet'), findsOneWidget);
    expect(find.text('Joined, active for 15 days, number verified'), findsOneWidget);
    expect(find.text('+750'), findsOneWidget);
    expect(referralShareWords('K7PQ2MXR'), contains('K7PQ2MXR'));

    await tester.enterText(find.byKey(const ValueKey('referral-enter')), 'NOPE');
    await tester.tap(find.byKey(const ValueKey('referral-enter-go')));
    await tester.pump();
    await tester.pump();
    expect(find.text('No one has that code. Check it and try again.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('referral-enter')), 'ABCD2345');
    await tester.tap(find.byKey(const ValueKey('referral-enter-go')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('referral-enter')), findsNothing, reason: 'one code, once');
    expect(find.text('Invited by @maya'), findsOneWidget);
    expect(asked.map((a) => a['dir']), ['referral?', 'referral-claim', 'referral-claim']);
    await h.again(tester, 'referral');
  });

  testWidgets('no code without a number: the page says how to get one', (tester) async {
    final h = await SpaceHarness.load(tester);
    Me.instance.asking = (what) async => {'dir': 'referral', 'needPhone': true, 'canClaim': false, 'friends': const [], 'earned': 0, 'locked': 0, 'amounts': const {}};
    addTearDown(() => Me.instance.asking = null);
    await h.shoot(tester, const ReferralPage(), 'referral-no-phone');
    expect(find.byKey(const ValueKey('referral-need-phone')), findsOneWidget);
    expect(find.byKey(const ValueKey('referral-code')), findsNothing);
  });

  // Matt, 2026-12-08: "on the friends page show a card for your affiliate code and the invite link".
  testWidgets('the Friends page\'s card: your invite code and link to copy, or how to get a code', (tester) async {
    final h = await SpaceHarness.load(tester);
    await tester.runAsync(() => Me.instance.start(MemoryMeStore()..set('me_username', 'matt'), ValueNotifier(0), () => null));
    addTearDown(() => tester.runAsync(() => Me.instance.start(MemoryMeStore(), ValueNotifier(0), () => null)));
    const standing = {'dir': 'referral', 'code': 'K7PQ2MXR', 'needPhone': false, 'canClaim': false, 'friends': [], 'earned': 0, 'locked': 0, 'amounts': {'join': 50, 'active': 200, 'phone': 500, 'days': 15}};
    await h.shoot(tester, const SingleChildScrollView(child: InviteCodeCard(standing: standing)), 'invite-card');
    expect(find.text('K7PQ2MXR'), findsOneWidget);
    expect(find.textContaining('up to 750 Stardust each'), findsOneWidget);
    final link = referralLink('matt', 'K7PQ2MXR');
    expect(link, endsWith('/add/matt?ref=K7PQ2MXR'));
    expect(find.text(link), findsOneWidget);
    expect(referralLink('matt', 'K7PQ2MXR', id: 'ab' * 16), contains('/add/matt?ref=K7PQ2MXR#'));
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    await tester.tap(find.byKey(const ValueKey('invite-card-link')));
    await tester.pump(const Duration(seconds: 3));
    expect(copied, link);

    await tester.pumpWidget(const SizedBox());
    await h.shoot(tester, const SingleChildScrollView(child: InviteCodeCard(standing: {'dir': 'referral', 'needPhone': true, 'friends': []})), 'invite-card-no-phone');
    expect(find.byKey(const ValueKey('invite-card-need-phone')), findsOneWidget);
    expect(find.byKey(const ValueKey('invite-card-link')), findsNothing);
  });
}
