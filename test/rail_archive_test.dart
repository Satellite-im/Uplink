import 'dart:io';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/art/app_icon.dart' show AppIcon;
import 'package:ghost_messaging/l10n/words.dart';
import 'package:ghost_messaging/sms.dart';
import 'package:ghost_messaging/ui/common.dart' show IconTap;
import 'package:ghost_messaging/ui/conversations.dart';
import 'package:ghost_messaging/ui/nav_bar.dart';
import 'package:ghost_messaging/ui/nav_style.dart';
import 'package:ghost_messaging/ui/shell.dart';

import 'support/list_harness.dart';

/// The rail has no Archive ring (Matt, 2026-12-04: "remove archived from the navigation rail"): beside it the way to
/// the archive is the Archived row at the foot of Messages, with how many are archived and, red as the ring's number
/// was (GMFB-14), how many of them are unread. Open, the archive is in Messages' place, Home lit.
Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _fonts() async {
  final loader = FontLoader('Inter Variable')..addFont(File('assets/fonts/InterVariable-latin.ttf').readAsBytes().then((b) => ByteData.view(Uint8List.fromList(b).buffer)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  late ListPhone phone;
  setUp(() {
    phone = ListPhone([
      ListPhone.conversation(1, '+15550001', 'hey', name: 'Maya'),
      ListPhone.conversation(2, '+15550002', 'old news', name: 'Sam', archived: true),
      ListPhone.conversation(3, '+15550003', 'did you see?', name: 'Riley', archived: true, unread: true),
      ListPhone.conversation(4, '+15550004', 'later', name: 'Jo', archived: true),
    ])..install();
  });

  Future<void> frame(WidgetTester tester, {NavStyle style = NavStyle.rail, TextDirection direction = TextDirection.ltr, String platform = 'mobile'}) async {
    final sheet = await loadSheet(tester);
    final shell = direction == TextDirection.ltr ? const AppShell() : const Directionality(textDirection: TextDirection.rtl, child: AppShell());
    await pumpScreen(tester, sheet, shell, AppState()..set(NavStyle.pref, style.name), platform: platform, size: platform == 'desktop' ? const Size(1100, 800) : const Size(412, 892));
    await settle(tester);
  }

  Finder archivedPage() => find.byWidgetPredicate((w) => w is ConversationsScreen && w.archived).hitTestable();

  /// Long enough for the list to read a change again (ConversationFeed's settle and settleMost) and for the archive to
  /// be counted after it.
  Future<void> later(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The row says "Archived" and, apart so that a long word is cut short and never the number, " (n)".
  void says(int n, {bool skipOffstage = true}) {
    final row = find.byKey(const ValueKey('archived-row'), skipOffstage: skipOffstage);
    expect(find.descendant(of: row, matching: find.text('Archived', skipOffstage: skipOffstage)), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text(' ($n)', skipOffstage: skipOffstage)), findsOneWidget, reason: '$n archived');
  }

  for (final platform in ['mobile', 'desktop']) {
    testWidgets('beside the rail the archive is a row at the foot of Messages, not a ring ($platform)', (tester) async {
      await frame(tester, platform: platform);
      expect(_key('rail-archive'), findsNothing, reason: 'no Archive ring on the rail');
      expect(_key('rail-word-archive'), findsNothing);
      for (final id in ['new', 'contacts', 'settings']) {
        expect(_key('rail-$id'), findsOneWidget, reason: 'the rest of the rail\'s foot stays: $id');
      }

      final row = _key('archived-row');
      expect(row, findsOneWidget);
      says(3);
      expect(find.descendant(of: _key('archived-row-unread'), matching: find.text('1')), findsOneWidget, reason: 'one of them is unread');
      // At the foot: under every conversation in Messages.
      expect(tester.getTopLeft(row).dy, greaterThan(tester.getBottomLeft(find.text('Maya')).dy));

      // Pressed: the archive in Messages' place, as the ring opened it, and Home the ring lit.
      await tester.tap(row);
      await settle(tester);
      expect(archivedPage(), findsOneWidget);
      expect(tester.widget<NavRing>(_key('rail-home')).shown, isTrue, reason: 'the archive is Messages\' own');
      expect(find.text('Riley'), findsOneWidget);

      // Home goes back to Messages.
      await tester.tap(_key('rail-home'));
      await settle(tester);
      expect(archivedPage(), findsNothing);
      expect(row, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  // Home, in Uplink's mark, is the way back from anywhere (Matt, 2026-12-08: "convert it to be a global \"home\"
  // button"): Settings, the archive and the conversation open beside the list are all put away.
  for (final platform in ['mobile', 'desktop']) {
    testWidgets('Home puts away Settings, the archive and the open conversation ($platform)', (tester) async {
      await frame(tester, platform: platform);
      expect(tester.widget<NavRing>(_key('rail-home')).item.label, 'Home');
      final shell = AppShellState.live!;
      // Beside the list on a computer (on a phone the conversation is the whole screen, the rail under it).
      if (platform == 'desktop') {
        await tester.tap(find.text('Maya'));
        await settle(tester);
        expect(shell.thread, 1, reason: 'Maya\'s is open');
        await tester.tap(_key('rail-home'));
        await settle(tester);
        expect(shell.thread, isNull, reason: 'Home put the conversation away');
      }

      await tester.tap(_key('archived-row'));
      await settle(tester);
      expect(archivedPage(), findsOneWidget);
      shell.settings();
      await settle(tester);
      expect(shell.settingsOpen, isTrue);
      await tester.tap(_key('rail-home'));
      await settle(tester);
      expect(shell.settingsOpen, isFalse);
      expect(archivedPage(), findsNothing);
      expect(find.text('Maya').hitTestable(), findsOneWidget, reason: 'the conversations, as the app opens');
      expect(tester.widget<NavRing>(_key('rail-home')).shown, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the row\'s red number goes once the archived ones are read', (tester) async {
    await frame(tester);
    expect(_key('archived-row-unread'), findsOneWidget);
    phone.conversations.firstWhere((c) => c['id'] == 3)['unread'] = false;
    await AppShellState.live!.countArchivedUnread();
    await settle(tester);
    expect(_key('archived-row-unread'), findsNothing, reason: 'read, so no number');
    says(3);
  });

  testWidgets('nothing archived, no row', (tester) async {
    for (final c in phone.conversations) {
      c['archived'] = false;
    }
    await frame(tester);
    expect(_key('archived-row'), findsNothing);
    expect(_key('rail-archive'), findsNothing);
  });

  // Archiving the last conversation must not lose the way back to it: the row is under the empty list too.
  testWidgets('with every conversation archived, the row is under the empty list and opens the archive', (tester) async {
    for (final c in phone.conversations) {
      c['archived'] = true;
    }
    await frame(tester);
    expect(find.text('No conversations yet'), findsOneWidget);
    final row = _key('archived-row');
    says(4);
    expect(tester.getTopLeft(row).dy, greaterThan(tester.getBottomLeft(find.text('No conversations yet')).dy));
    await tester.tap(row);
    await settle(tester);
    expect(archivedPage(), findsOneWidget);
    expect(find.text('Maya'), findsOneWidget);
  });

  // A computer with no phone, an iPhone and the web list only what is not archived: the row counts by the backend's own
  // number, so it neither goes nor says nought once the list has been read.
  testWidgets('where the list leaves the archived out, the row counts them all the same', (tester) async {
    phone = ListPhone([...phone.conversations], listsArchived: false)..install();
    await frame(tester);
    says(3);
    expect(find.text('Sam'), findsNothing, reason: 'the list itself has none of the archived');
  });

  // The row's number was counted again only as Messages was read, and kept saying three once the archive was emptied
  // from its own page (review, 2026-12-04): it goes by the archive page's own count too, and by any change.
  testWidgets('where the list leaves the archived out, the row goes by the archive page\'s own count', (tester) async {
    phone = ListPhone([...phone.conversations], listsArchived: false)..install();
    await frame(tester);
    says(3);
    // Two moved back out elsewhere: the archive's page, opened, has one, and Messages under it hears so.
    for (final id in [2, 4]) {
      phone.conversations.firstWhere((c) => c['id'] == id)['archived'] = false;
    }
    await tester.tap(_key('archived-row'));
    await settle(tester);
    expect(archivedPage(), findsOneWidget);
    expect(find.text('Sam'), findsNothing);
    says(1, skipOffstage: false);
  });

  testWidgets('a change to a conversation counts the archive again: brought back out, the row follows, and goes', (tester) async {
    await frame(tester);
    says(3);
    for (final id in [2, 4]) {
      phone.conversations.firstWhere((c) => c['id'] == id)['archived'] = false;
      Sms.instance.changes.add(id);
    }
    await tester.pump(const Duration(milliseconds: 700));
    await settle(tester);
    says(1);
    phone.conversations.firstWhere((c) => c['id'] == 3)['archived'] = false;
    Sms.instance.changes.add(3);
    await tester.pump(const Duration(milliseconds: 700));
    await settle(tester);
    expect(_key('archived-row'), findsNothing, reason: 'nothing archived now');
  });

  // A language's long word for "Archived" is cut short, not pushed past the row's end with the counts after it; the
  // word is cut, never how many (review, 2026-12-04: "Archivierte Unterhaltungen, Gruppen und Bereiche (…").
  testWidgets('a long label is cut short, and how many and the red count stay whole and in sight', (tester) async {
    Words.instance.setForTest('de', const {'Archived': 'Archivierte Unterhaltungen, Gruppen und Bereiche'});
    addTearDown(() => Words.instance.setForTest('en', const {}));
    await frame(tester);
    expect(tester.takeException(), isNull, reason: 'no overflow');
    RenderParagraph text(String key) => tester.renderObject<RenderParagraph>(find.descendant(of: _key(key), matching: find.byType(RichText)));
    expect(text('archived-row-label').didExceedMaxLines, isTrue, reason: 'the word is cut short');
    final said = text('archived-row-count');
    expect(said.text.toPlainText(), ' (3)');
    expect(said.size.width, greaterThanOrEqualTo(said.getMaxIntrinsicWidth(double.infinity) - 0.5), reason: 'how many, whole');
    final row = tester.getRect(_key('archived-row'));
    for (final key in ['archived-row-count', 'archived-row-unread']) {
      final r = tester.getRect(_key(key));
      expect(r.right, lessThanOrEqualTo(row.right + 0.5), reason: key);
      expect(r.left, greaterThanOrEqualTo(row.left - 0.5), reason: key);
    }
  });

  // Android's list has the archived in it, flagged, and moving them back out from the archive's page says nothing of
  // it (review, 2026-12-04: Messages kept them as archived and the row kept its count): the archive page's own count
  // tells Messages under it, which reads those rows again, so they are back in Messages and the row goes.
  testWidgets('everything moved back out from the archive\'s page is back in Messages, and the row goes', (tester) async {
    await frame(tester);
    says(3);
    expect(find.text('Sam'), findsNothing, reason: 'listed, but archived');
    await tester.longPress(_key('archived-row'));
    await settle(tester);
    await tester.tap(find.text('Select all'));
    await settle(tester);
    expect(archivedPage(), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is IconTap && w.label == 'Unarchive'));
    await settle(tester);
    expect(phone.asked.where((a) => a.startsWith('archive ')).toSet(), {'archive 2 false', 'archive 3 false', 'archive 4 false'});
    await tester.tap(_key('rail-home'));
    await settle(tester);
    expect(archivedPage(), findsNothing);
    expect(_key('archived-row'), findsNothing, reason: 'nothing archived now');
    for (final name in ['Maya', 'Sam', 'Riley', 'Jo']) {
      expect(find.text(name), findsOneWidget, reason: '$name back in Messages');
    }
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });

  // Undo in the toast archives them again, which Android says nothing of either: Sms.archive says it (review,
  // 2026-12-04: they stayed in Messages, archived, with the row saying three).
  testWidgets('Undo after moving them back out archives them again, out of Messages, the row back to three', (tester) async {
    await frame(tester);
    await tester.longPress(_key('archived-row'));
    await settle(tester);
    await tester.tap(find.text('Select all'));
    await settle(tester);
    await tester.tap(find.byWidgetPredicate((w) => w is IconTap && w.label == 'Unarchive'));
    await later(tester);
    await tester.tap(find.text('Undo'));
    await later(tester);
    expect([for (final c in phone.conversations) if (c['archived'] == true) c['id']], [2, 3, 4]);
    await tester.tap(_key('rail-home'));
    await later(tester);
    says(3);
    for (final name in ['Sam', 'Riley', 'Jo']) {
      expect(find.text(name), findsNothing, reason: '$name archived again');
    }
    expect(find.text('Maya'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });

  // Archived from the conversation's own settings, or by blocking its sender: the app's own call, which Android's store
  // says nothing of. Messages lets it go and the row counts it, whether or not the list carries the archived.
  for (final carried in [true, false]) {
    testWidgets('archived from elsewhere, it leaves Messages and the row counts it (archived ${carried ? 'in the list' : 'left out of it'})', (tester) async {
      if (!carried) phone = ListPhone([...phone.conversations], listsArchived: false)..install();
      await frame(tester);
      says(3);
      await Sms.instance.archive(1, true);
      await later(tester);
      expect(find.text('Maya'), findsNothing);
      says(4);
      await Sms.instance.archive(1, false);
      await later(tester);
      expect(find.text('Maya'), findsOneWidget, reason: 'brought back out');
      says(3);
    });
  }

  // Changed where the app said nothing of it (on another device, say): the archive page's own count, lower than the
  // rows Messages holds as archived, has those rows read again.
  testWidgets('moved out unannounced, the archive page\'s count brings them back into Messages', (tester) async {
    await frame(tester);
    for (final id in [2, 3, 4]) {
      phone.conversations.firstWhere((c) => c['id'] == id)['archived'] = false;
    }
    says(3);
    await tester.tap(_key('archived-row'));
    await later(tester);
    expect(archivedPage(), findsOneWidget);
    await tester.tap(_key('rail-home'));
    await later(tester);
    expect(_key('archived-row'), findsNothing);
    for (final name in ['Maya', 'Sam', 'Riley', 'Jo']) {
      expect(find.text(name), findsOneWidget, reason: '$name in Messages');
    }
  });

  // A text in a conversation Messages holds, not archived, can't change the archive, so it isn't read for it; a change
  // in one archived has it read once, for both numbers (review, 2026-12-04: two whole readings after every change).
  testWidgets('a change in a conversation not archived reads nothing of the archive; one archived, once', (tester) async {
    await frame(tester);
    await later(tester);
    final reads = phone.archiveReads;
    final counts = phone.archiveCounts;
    Sms.instance.changes.add(1);
    await later(tester);
    expect(phone.archiveReads, reads, reason: 'Maya\'s is not archived');
    Sms.instance.changes.add(3);
    await later(tester);
    expect(phone.archiveReads, reads + 1, reason: 'Riley\'s is: one reading');
    expect(phone.archiveCounts, counts, reason: 'its length is the count');
    says(3);
    expect(find.descendant(of: _key('archived-row-unread'), matching: find.text('1')), findsOneWidget);
  });

  // The Archive ring's own menu went with it from the rail: the row has it, by a long press and by the other button.
  testWidgets('the row\'s menu marks everything in the archive read', (tester) async {
    await frame(tester);
    await tester.longPress(_key('archived-row'));
    await settle(tester);
    expect(find.text('Mark all as read'), findsOneWidget);
    expect(find.text('Select all'), findsOneWidget);
    await tester.tap(find.text('Mark all as read'));
    await settle(tester);
    expect(phone.asked, contains('markRead 3'), reason: 'Riley\'s, the one unread in the archive');
    expect(_key('archived-row-unread'), findsNothing, reason: 'nothing unread there now');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the row\'s menu opens the archive with everything in it chosen', (tester) async {
    await frame(tester);
    await tester.longPress(_key('archived-row'));
    await settle(tester);
    await tester.tap(find.text('Select all'));
    await settle(tester);
    expect(find.byWidgetPredicate((w) => w is ConversationsScreen && w.archived && w.selectAll).hitTestable(), findsOneWidget);
    expect(tester.widget<NavRing>(_key('rail-home')).shown, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a computer the other button opens the same menu', (tester) async {
    await frame(tester, platform: 'desktop');
    await tester.tap(_key('archived-row'), buttons: kSecondaryButton);
    await settle(tester);
    expect(find.text('Mark all as read'), findsOneWidget);
    expect(find.text('Select all'), findsOneWidget);
    expect(archivedPage(), findsNothing, reason: 'the menu, not the archive');
  });

  // Mirrored, as Arabic, Hebrew, Persian and Urdu draw the app: the row reads from the right, its mark first.
  testWidgets('right to left the row reads from the right', (tester) async {
    await frame(tester, direction: TextDirection.rtl);
    final row = _key('archived-row');
    final words = tester.getCenter(_key('archived-row-label')).dx;
    final said = tester.getCenter(_key('archived-row-count')).dx;
    final count = tester.getCenter(_key('archived-row-unread')).dx;
    final mark = tester.getCenter(find.descendant(of: row, matching: find.byType(AppIcon))).dx;
    expect(mark, greaterThan(words), reason: 'the mark at the start, the right');
    expect(said, lessThan(words), reason: 'how many after the word, to its left');
    expect(count, lessThan(said), reason: 'the red number at the end, the left');
  });

  // Only the rail lost its ring: the pills keep Archive, and the list in their frame no row.
  for (final style in [NavStyle.dock, NavStyle.classic]) {
    testWidgets('the ${style.name} pill keeps its Archive ring, and Messages no row', (tester) async {
      await frame(tester, style: style);
      expect(tester.widget<NavPill>(find.byType(NavPill)).items.map((i) => i.id), contains('archive'));
      expect(_key('archived-row'), findsNothing);
    });
  }
}
