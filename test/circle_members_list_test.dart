import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/me/pictures.dart' show ProfilePictures;
import 'package:ghost_messaging/ui/circles/members_drawer.dart';
import 'package:ghost_messaging/ui/circles/new_circle.dart' show CirclePerson;
import 'package:ghost_messaging/ui/drawer_head.dart';
import 'package:ghost_messaging/ui/name_tags.dart' show NameTag;
import 'package:glacier/glacier.dart';

import 'support/space_call_harness.dart';

/// A circle's members list, as Discord lists a server's (Matt, 2026-11-29: "refresh the users list on circles to be
/// more like discord"): who is on grouped under what they are, who is away under Offline, each with a dot. Its
/// picture is written to test/shots/circle-members-list-*.png with --update-goldens.
const _people = [
  CirclePerson(id: 'o', name: 'Matt', owner: true, here: true, me: true, hue: 'orange', status: 'Shipping 0.12'),
  CirclePerson(id: 'a1', name: 'Maya Chen', admin: true, here: true, hue: 'indigo', status: 'Playing Hades II'),
  CirclePerson(id: 'a2', name: 'Riley Park', admin: true, hue: 'indigo'),
  CirclePerson(id: 't1', name: 'Sam Rivera', here: true, hue: 'green', roleName: 'Testers'),
  CirclePerson(id: 't2', name: 'Jo Tan', here: true, hue: 'green', roleName: 'Testers', status: 'Out climbing'),
  CirclePerson(id: 'm1', name: 'Ben Ortiz', here: true),
  CirclePerson(id: 't3', name: 'Ana Silva', hue: 'green', roleName: 'Testers'),
  CirclePerson(id: 'm2', name: 'Kevin Wu'),
];

void main() {
  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
  });

  test('who is on is grouped under what they are in the circle, and everyone away is Offline, at the foot', () {
    final groups = circleMemberGroups(_people);
    expect([for (final g in groups) '${g.title} ${g.people.length}'], ['Owner 1', 'Admins 1', 'Testers 2', 'Online 1', 'Offline 3']);
    expect(groups.last.away, isTrue);
    expect([for (final p in groups.last.people) p.name], ['Riley Park', 'Ana Silva', 'Kevin Wu'], reason: 'an admin who is away is among Offline, in the roles\' order');
    expect(groups.where((g) => !g.away).expand((g) => g.people).every((p) => p.here), isTrue);
    // Nobody on but the owner: no empty headings.
    expect([for (final g in circleMemberGroups(const [CirclePerson(id: 'o', name: 'Matt', owner: true, here: true), CirclePerson(id: 'x', name: 'Ana')])) g.title], ['Owner', 'Offline']);
  });

  testWidgets('each row has a dot for on or away and says what the person says; a press opens them', (tester) async {
    final h = await SpaceHarness.load(tester);
    final pressed = <String>[];
    Widget page(BuildContext context) {
      final t = context.tokens;
      return Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          margin: EdgeInsets.all(t.space(3)),
          decoration: BoxDecoration(color: t.color('app-paper-2'), borderRadius: BorderRadius.circular(t.radius('xl'))),
          padding: EdgeInsets.all(t.space(3)),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final g in circleMemberGroups(_people)) ...[
              Padding(padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(2), t.space(2), 0), child: DrawerHeading('${g.title} — ${g.people.length}')),
              for (final p in g.people) CircleMemberRow(key: ValueKey('circle-member-${p.id}'), person: p, onPress: () => pressed.add(p.id)),
              SizedBox(height: t.space(3)),
            ],
          ]),
        ),
      );
    }

    for (final dark in [false, true]) {
      await h.shoot(tester, Builder(builder: page), 'circle-members-list', dark: dark);
    }
    expect(find.text('ADMINS — 1'), findsOneWidget);
    expect(find.text('OFFLINE — 3'), findsOneWidget);
    expect(find.text('Playing Hades II'), findsOneWidget);
    expect(find.byKey(const ValueKey('circle-member-dot-a1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('circle-member-t2')));
    expect(pressed, ['t2']);
  });

  testWidgets('a member whose picture this device has is drawn with it, not their initial (GMFB-80)', (tester) async {
    final h = await SpaceHarness.load(tester);
    // A 1x1 PNG.
    const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    ProfilePictures.instance.keep('m1', png);
    addTearDown(() => ProfilePictures.instance.keep('m1', ''));
    await h.shoot(
      tester,
      Builder(builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
            for (final p in const [CirclePerson(id: 'm1', name: 'Ben Ortiz', here: true), CirclePerson(id: 'm2', name: 'Kevin Wu')])
              CircleMemberRow(key: ValueKey('circle-member-${p.id}'), person: p, onPress: () {}),
          ])),
      'circle-members-pictures',
    );
    Finder imageIn(String id) => find.descendant(of: find.byKey(ValueKey('circle-member-$id')), matching: find.byType(Image));
    expect(imageIn('m1'), findsOneWidget, reason: 'Ben\'s kept picture is his face');
    expect(imageIn('m2'), findsNothing, reason: 'Kevin has none here: his initial');
    expect(find.descendant(of: find.byKey(const ValueKey('circle-member-m2')), matching: find.text('K')), findsOneWidget);
  });

  testWidgets('a member wearing a nameplate is shown on it; one without, by their name in their role\'s colour', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    const people = [
      CirclePerson(id: 'a1', name: 'Maya Chen', admin: true, here: true, hue: 'indigo', status: 'Playing Hades II', nameplate: 'bolt'),
      CirclePerson(id: 't1', name: 'Sam Rivera', here: true, nameplate: 'controller'),
      CirclePerson(id: 'm1', name: 'Ben Ortiz', here: true),
      CirclePerson(id: 'm2', name: 'Kai Wu', nameplate: 'from-a-newer-build'),
    ];
    for (final dark in [false, true]) {
      await h.shoot(
        tester,
        Builder(builder: (context) => Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(12),
                color: context.tokens.color('app-paper-2'),
                child: Column(mainAxisSize: MainAxisSize.min, children: [for (final p in people) CircleMemberRow(key: ValueKey('circle-member-${p.id}'), person: p, onPress: () {})]),
              ),
            )),
        'circle-members-nameplates',
        dark: dark,
      );
    }
    expect(find.byKey(const ValueKey('circle-member-plate-a1')), findsOneWidget);
    expect(find.byKey(const ValueKey('circle-member-plate-t1')), findsOneWidget);
    expect(find.byKey(const ValueKey('circle-member-plate-m1')), findsNothing);
    expect(find.byKey(const ValueKey('circle-member-plate-m2')), findsNothing, reason: 'a plate this build hasn\'t got: the name alone');
    expect(find.text('Kai Wu'), findsOneWidget);
    expect(find.byType(NameTag), findsNWidgets(2));
    expect(find.text('Playing Hades II'), findsOneWidget, reason: 'what they say stays under the plate');
  });
}
