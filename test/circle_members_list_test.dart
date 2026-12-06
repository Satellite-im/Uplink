import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/friends/buddies.dart';
import 'package:ghost_messaging/me/pictures.dart' show ProfilePictures;
import 'package:ghost_messaging/net/packet.dart' show Envelope;
import 'package:ghost_messaging/ui/hangout_screen.dart' show SpacePicture;
import 'package:ghost_messaging/ui/circles/members_drawer.dart';
import 'package:ghost_messaging/ui/common.dart' show Avatar;
import 'package:ghost_messaging/ui/circles/new_circle.dart' show CirclePerson;
import 'package:ghost_messaging/ui/drawer_head.dart';
import 'package:ghost_messaging/ui/name_tags.dart' show GalaxyFrame, GalaxyWings, NameTag, galaxyId, galaxyTop;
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

/// Friends as this device keeps them, and nothing sent anywhere.
class _KeptBuddies implements BuddiesPort {
  _KeptBuddies(this.list);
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
    // A little under the share anyone's face wears it (Matt, 2026-12-06: "make them a bit smaller than standard in the
    // member list"), and away a grey disc with no grey outline (2026-12-05: "remove the border from the offline
    // indicator circle").
    expect(tester.getSize(find.byKey(const ValueKey('circle-member-dot-a1'))), Size.square(Avatar.dotInListOn(38)));
    expect(Avatar.dotInListOn(38), lessThan(Avatar.dotOn(38)));
    final away = tester.widget<Container>(find.byKey(const ValueKey('circle-member-dot-m2'))).decoration! as BoxDecoration;
    final ground = tester.element(find.byKey(const ValueKey('circle-member-dot-m2'))).tokens.color('app-paper-2');
    expect(away.color, isNot(ground), reason: 'filled, not a ring');
    expect((away.border! as Border).top.color, ground, reason: 'ringed only in the drawer\'s own ground, as the green one is');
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

  // A friend away from a space, with no picture of theirs kept for it here, is the picture they sent as a friend, as the
  // members list draws them; until 2026-12-03 they were their initial in its chat, its call and its list of who is in
  // voice. Someone who is no friend and has none kept is still their initial.
  testWidgets('a friend away from a space is drawn with the picture they sent, not their initial', (tester) async {
    final h = await SpaceHarness.load(tester);
    const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final buddies = Buddies(_KeptBuddies(const [Buddy(username: 'maya', id: 'a', key: 'k', name: 'Maya Chen', picture: png)]));
    await tester.runAsync(buddies.start);
    Buddies.instance = buddies;
    addTearDown(() => Buddies.instance = null);
    final room = h.room();
    await h.shoot(
      tester,
      Column(mainAxisSize: MainAxisSize.min, children: [
        for (final id in ['a', 'c']) SpacePicture(key: ValueKey('space-face-$id'), room: room, id: id, builder: (context, picture) => Text(picture == null ? 'initial' : 'picture')),
      ]),
      'space-friend-picture',
    );
    expect(find.descendant(of: find.byKey(const ValueKey('space-face-a')), matching: find.text('picture')), findsOneWidget, reason: 'Maya, a friend, away: the picture she sent');
    expect(find.descendant(of: find.byKey(const ValueKey('space-face-c')), matching: find.text('initial')), findsOneWidget, reason: 'Riley, no friend, none kept');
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

  // GMFB-107 (tintin): a Galaxy plate's wings hung over what the person says under their name.
  testWidgets('a winged plate fits the name\'s line, its wings and all, over what they say', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final people = [
      CirclePerson(id: 'o', name: 'Matt', owner: true, here: true, status: 'Chirp Music', nameplate: galaxyId(galaxyTop, GalaxyWings.prismatic, GalaxyFrame.uplink)),
      CirclePerson(id: 'a1', name: 'Maya Chen', here: true, status: 'Playing Hades II', nameplate: galaxyId(galaxyTop, GalaxyWings.moonfae, GalaxyFrame.filigree)),
      const CirclePerson(id: 'm1', name: 'Ben Ortiz', here: true, status: 'Out climbing'),
    ];
    await h.shoot(
      tester,
      Builder(builder: (context) => Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: 272,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              color: context.tokens.color('app-paper-2'),
              child: Column(mainAxisSize: MainAxisSize.min, children: [for (final p in people) CircleMemberRow(key: ValueKey('circle-member-${p.id}'), person: p, onPress: () {})]),
            ),
          )),
      'circle-members-galaxy',
      dark: true,
      dir: '../build/members',
    );
    for (final (id, says) in [('o', 'Chirp Music'), ('a1', 'Playing Hades II')]) {
      final plate = tester.getRect(find.byKey(ValueKey('circle-member-plate-$id')));
      expect(plate.height, lessThanOrEqualTo(CircleMemberRow.plateLine + 0.5), reason: 'the plate\'s box held to its line');
      expect(tester.getRect(find.text(says)).top, greaterThanOrEqualTo(plate.bottom - 0.5), reason: 'what they say under it');
    }
    expect(tester.takeException(), isNull);
  });

  // Matt, 2026-12-04: "on some nameplates they're comically large please unify them all to be small". A plate with
  // nothing round it (brackets, a line under the name) was blown up to fill the whole line, twice a plain name's size.
  testWidgets('a plate is only ever made smaller to fit its line, never larger than a name alone', (tester) async {
    final h = await SpaceHarness.load(tester);
    addTearDown(tester.view.reset);
    final people = [
      const CirclePerson(id: 'd', name: 'david', here: true, status: 'learning about local ai models'),
      const CirclePerson(id: 'k', name: 'kevin', here: true, status: 'Playing wallpaper_engine', nameplate: 'brackets'),
      const CirclePerson(id: 's', name: 'fluffyvee', here: true, status: 'Out climbing', nameplate: 'squiggle'),
      CirclePerson(id: 'g', name: 'Matt', here: true, status: 'Chirp Music', nameplate: galaxyId(galaxyTop, GalaxyWings.prismatic, GalaxyFrame.uplink)),
    ];
    await h.shoot(
      tester,
      Align(child: SizedBox(width: 272, child: Column(mainAxisSize: MainAxisSize.min, children: [for (final p in people) CircleMemberRow(person: p, onPress: () {})]))),
      'circle-members-plate-sizes',
      dark: true,
      dir: '../build/members',
    );
    final plain = tester.getRect(find.text('david')).height;
    for (final id in ['k', 's']) {
      expect(tester.getRect(find.byKey(ValueKey('circle-member-plate-$id'))).height, lessThanOrEqualTo(plain), reason: 'no taller than a name alone');
    }
    // A plate with nothing round it sits as close over what they say as a name alone does.
    double gap(String name, String says) => tester.getRect(find.text(says)).top - tester.getRect(find.text(name)).bottom;
    expect(gap('kevin', 'Playing wallpaper_engine'), lessThanOrEqualTo(gap('david', 'learning about local ai models') + 0.5));
    expect(tester.getRect(find.byKey(const ValueKey('circle-member-plate-g'))).height, lessThanOrEqualTo(CircleMemberRow.plateLine + 0.5));
    expect(tester.takeException(), isNull);
  });
}
