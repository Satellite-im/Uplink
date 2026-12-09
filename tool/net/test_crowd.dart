import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circle.dart';
import 'package:ghost_messaging/circles/circles.dart' show CircleRoom;
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart';

/// A crowd of test accounts for a private circle made to be broken (Matt, 2026-12-09: "I'll create a new private circle
/// called "Break Uplink" and we'll spam it with users and messages but it will be private to only these test users
/// instead of the main alpha", then "Make this script be able to scale up to have thousands of users as well"). Each
/// account is a real identity of its own with an ordinary person's name; they are test accounts, kept to that circle,
/// never put in front of real testers as people. Run as the updates bot is (tool/net/updates_bot.dart):
///
///     flutter test tool/net/test_crowd.dart --dart-define=DO=make --dart-define=COUNT=40
///     flutter test tool/net/test_crowd.dart --dart-define=DO=join --dart-define=LINK='https://satellite.im/join/#c.…'
///     flutter test tool/net/test_crowd.dart --dart-define=DO=chat --dart-define=MESSAGES=200
///     flutter test tool/net/test_crowd.dart --dart-define=DO=list
///
/// - make: adds accounts until there are COUNT (keys made here, names drawn from [_first] × [_last], none twice).
///   Running it again with a larger COUNT keeps the ones there and adds the rest: 40 today, 5000 tomorrow.
/// - join: every account not yet in LINK's circle comes in and says it joined, POOL at a time (default 25). The link
///   is kept, so later runs need no LINK; a new LINK starts the joins over for that circle.
/// - chat: MESSAGES messages (default 100) by accounts picked at random, in SPACE (default the circle's first space),
///   GAP ms apart (default 300), from up to POOL accounts connected at once. Words come from [_lines]: ordinary chat
///   and the awkward cases (long, emoji only, right to left, Markdown, code, links, many lines).
/// - list: who is kept, and who has joined.
/// - FROM / TO (with join or chat): only the accounts numbered FROM to TO-1, to spread a big crowd over runs.
///
/// Everything is kept in ~/.config/uplink/test-accounts/crowd.json, readable by this Mac's user alone, never in the
/// repository (which is public). HUB is the relay's hub, satellite.im's by default.
const doing = String.fromEnvironment('DO', defaultValue: 'list');
const link = String.fromEnvironment('LINK');
const hub = String.fromEnvironment('HUB', defaultValue: 'wss://satellite.im/hub');
const count = int.fromEnvironment('COUNT', defaultValue: 40);
const pool = int.fromEnvironment('POOL', defaultValue: 25);
const messages = int.fromEnvironment('MESSAGES', defaultValue: 100);
const gapMs = int.fromEnvironment('GAP', defaultValue: 300);
const spaceName = String.fromEnvironment('SPACE');
const from = int.fromEnvironment('FROM');
const to = int.fromEnvironment('TO', defaultValue: 1 << 30);

File get _saved => File('${Platform.environment['HOME']}/.config/uplink/test-accounts/crowd.json');

Map<String, dynamic> _read() => _saved.existsSync() ? (jsonDecode(_saved.readAsStringSync()) as Map).cast<String, dynamic>() : {};

void _write(Map<String, dynamic> m) {
  _saved.parent.createSync(recursive: true);
  Process.runSync('chmod', ['700', _saved.parent.path]);
  _saved.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(m));
  Process.runSync('chmod', ['600', _saved.path]);
}

/// One account: its name, its key, and the circles (by seed) it has joined.
class Person {
  Person(this.name, this.key, this.joined);
  factory Person.of(Map<String, dynamic> m) => Person(m['name'] as String, m['key'] as String, {...((m['joined'] as List?) ?? const []).cast<String>()});
  final String name;
  final String key;
  final Set<String> joined;
  NetKeys get keys => NetKeys.fromScalar(NetCrypto.unhex(key));
  Map<String, dynamic> toJson() => {'name': name, 'id': keys.id, 'key': key, 'joined': joined.toList()};
}

List<Person> _people(Map<String, dynamic> saved) => [for (final m in (saved['people'] as List?) ?? const []) Person.of((m as Map).cast<String, dynamic>())];

void _keep(Map<String, dynamic> saved, List<Person> people) => _write({...saved, 'people': [for (final p in people) p.toJson()]});

/// Ordinary names from many places, so a member list reads like people and not like a script.
const _first = [
  'Emma', 'Liam', 'Olivia', 'Noah', 'Ava', 'Ethan', 'Sophia', 'Mason', 'Isabella', 'Lucas', 'Mia', 'Logan', 'Amelia',
  'James', 'Harper', 'Benjamin', 'Evelyn', 'Jacob', 'Abigail', 'Michael', 'Emily', 'Daniel', 'Ella', 'Henry', 'Grace',
  'Jackson', 'Chloe', 'Sebastian', 'Zoe', 'Aiden', 'Nora', 'Matthew', 'Lily', 'Samuel', 'Hannah', 'David', 'Leah',
  'Joseph', 'Aria', 'Carter', 'Layla', 'Owen', 'Riley', 'Wyatt', 'Nina', 'John', 'Claire', 'Jack', 'Maya', 'Luke',
  'Sarah', 'Gabriel', 'Natalie', 'Isaac', 'Rachel', 'Ryan', 'Megan', 'Nathan', 'Lauren', 'Caleb', 'Jessica', 'Dylan',
  'Ashley', 'Tyler', 'Brittany', 'Kevin', 'Nicole', 'Brandon', 'Kayla', 'Justin', 'Amanda', 'Marcus', 'Tasha', 'Andre',
  'Keisha', 'Jamal', 'Imani', 'Darnell', 'Aaliyah', 'Malik', 'Jasmine', 'Terrence', 'Monique', 'Diego', 'Sofia',
  'Mateo', 'Valentina', 'Santiago', 'Camila', 'Alejandro', 'Lucia', 'Javier', 'Gabriela', 'Carlos', 'Mariana', 'Luis',
  'Daniela', 'Andrés', 'Paula', 'Miguel', 'Carmen', 'Rafael', 'Elena', 'Pablo', 'Ines', 'Hiroshi', 'Yuki', 'Kenji',
  'Aiko', 'Takumi', 'Haruka', 'Ren', 'Sakura', 'Min-jun', 'Ji-woo', 'Seo-yeon', 'Joon', 'Hye-jin', 'Wei', 'Mei',
  'Jun', 'Lin', 'Hao', 'Xiu', 'Chen', 'Ling', 'Arjun', 'Priya', 'Rohan', 'Ananya', 'Vikram', 'Divya', 'Rahul', 'Neha',
  'Aditya', 'Kavya', 'Sanjay', 'Pooja', 'Omar', 'Layla', 'Yusuf', 'Fatima', 'Karim', 'Amira', 'Tariq', 'Noor',
  'Hassan', 'Leila', 'Mehmet', 'Elif', 'Emre', 'Zeynep', 'Lars', 'Ingrid', 'Erik', 'Astrid', 'Sven', 'Freya', 'Mikael',
  'Sanna', 'Jonas', 'Lea', 'Felix', 'Hanna', 'Lukas', 'Marie', 'Matteo', 'Giulia', 'Lorenzo', 'Chiara', 'Luca',
  'Francesca', 'Pierre', 'Camille', 'Julien', 'Manon', 'Antoine', 'Chloé', 'Tomasz', 'Zofia', 'Piotr', 'Kasia',
  'Dmitri', 'Anastasia', 'Ivan', 'Katya', 'Oleksandr', 'Oksana', 'Kwame', 'Ama', 'Chidi', 'Ngozi', 'Tunde', 'Adaeze',
  'Kofi', 'Abena', 'Thabo', 'Naledi', 'Sipho', 'Zanele', 'Tane', 'Aroha', 'Finn', 'Siobhan', 'Ciaran', 'Aoife',
  'Rhys', 'Megan', 'Callum', 'Isla', 'Hamish', 'Eilidh', 'Mateus', 'Beatriz', 'Thiago', 'Larissa', 'Joao', 'Ana',
];
const _last = [
  'Smith', 'Johnson', 'Williams', 'Brown', 'Jones', 'Garcia', 'Miller', 'Davis', 'Rodriguez', 'Martinez', 'Hernandez',
  'Lopez', 'Gonzalez', 'Wilson', 'Anderson', 'Thomas', 'Taylor', 'Moore', 'Jackson', 'Martin', 'Lee', 'Perez',
  'Thompson', 'White', 'Harris', 'Sanchez', 'Clark', 'Ramirez', 'Lewis', 'Robinson', 'Walker', 'Young', 'Allen', 'King',
  'Wright', 'Scott', 'Torres', 'Nguyen', 'Hill', 'Flores', 'Green', 'Adams', 'Nelson', 'Baker', 'Hall', 'Rivera',
  'Campbell', 'Mitchell', 'Carter', 'Roberts', 'Turner', 'Phillips', 'Parker', 'Evans', 'Edwards', 'Collins',
  'Stewart', 'Morris', 'Murphy', 'Cook', 'Rogers', 'Morgan', 'Peterson', 'Cooper', 'Reed', 'Bailey', 'Bell', 'Kelly',
  'Howard', 'Ward', 'Cox', 'Diaz', 'Richardson', 'Wood', 'Watson', 'Brooks', 'Bennett', 'Gray', 'James', 'Reyes',
  'Cruz', 'Hughes', 'Price', 'Myers', 'Long', 'Foster', 'Sanders', 'Ross', 'Morales', 'Powell', 'Sullivan', 'Russell',
  'Ortiz', 'Jenkins', 'Gutierrez', 'Perry', 'Butler', 'Barnes', 'Fisher', 'Henderson', 'Coleman', 'Simmons',
  'Patterson', 'Jordan', 'Reynolds', 'Hamilton', 'Graham', 'Kim', 'Park', 'Choi', 'Jung', 'Kang', 'Tanaka', 'Suzuki',
  'Watanabe', 'Ito', 'Yamamoto', 'Nakamura', 'Kobayashi', 'Sato', 'Wang', 'Li', 'Zhang', 'Liu', 'Chen', 'Yang',
  'Huang', 'Zhao', 'Wu', 'Zhou', 'Patel', 'Shah', 'Sharma', 'Singh', 'Kumar', 'Gupta', 'Reddy', 'Iyer', 'Rao', 'Mehta',
  'Khan', 'Ali', 'Hussain', 'Ahmed', 'Rahman', 'Haddad', 'Nasser', 'Yilmaz', 'Demir', 'Kaya', 'Müller', 'Schmidt',
  'Schneider', 'Fischer', 'Weber', 'Becker', 'Hoffmann', 'Rossi', 'Russo', 'Ferrari', 'Esposito', 'Romano', 'Bianchi',
  'Dubois', 'Moreau', 'Laurent', 'Lefebvre', 'Girard', 'Fontaine', 'Novak', 'Kowalski', 'Nowak', 'Wiśniewski',
  'Ivanov', 'Petrov', 'Sokolov', 'Kovalenko', 'Shevchenko', 'Andersson', 'Johansson', 'Larsen', 'Hansen', 'Nielsen',
  'Lindqvist', 'Berg', 'Virtanen', 'Korhonen', "O'Brien", "O'Connor", 'Byrne', 'Walsh', 'McCarthy', 'MacDonald',
  'Fraser', 'Okafor', 'Mensah', 'Adeyemi', 'Okonkwo', 'Boateng', 'Dlamini', 'Nkosi', 'Silva', 'Santos', 'Oliveira',
  'Souza', 'Costa', 'Pereira', 'Almeida', 'Fernandes', 'Castro', 'Vargas', 'Mendoza', 'Ruiz', 'Navarro', 'Romero',
];

/// What the crowd says: ordinary chat first, then the cases a chat is most likely to draw wrongly.
const _lines = [
  'hey everyone 👋', 'anyone else here?', 'just joined, what are we testing today', 'lol', 'same', 'yep', 'nope',
  'brb', 'back', 'that\'s wild', 'ok this is kind of fast actually', 'is it just me or did that take a sec to send',
  'morning all', 'good night!', 'who made this circle', 'testing testing 1 2 3', 'does the typing dot show for you',
  'scrolling up works fine for me', 'notifications came through on my phone', 'just switched to dark mode, looks good',
  'can someone reply to this one', 'replying from the desktop app now', 'my coffee is cold again ☕', 'haha',
  'agreed', 'wait what', 'did anyone get that last message twice?', 'sending a long one next, brace yourselves',
  'I like the new icons', 'how many of us are in here now?', 'that\'s a lot of people', 'ok I\'ll stop spamming',
  'one more', 'this circle is chaos and I love it', 'the search found my old message, nice', 'pinging the room',
  '🔥🔥🔥', '😂', '👍', '🎉🎉', '🫠', '❤️', '👀',
  'Here is a much longer message, the kind someone writes when they have a lot to say and no patience to split it into '
      'several. It goes on past one line, then two, then a few more, so the bubble has to wrap, the preview has to cut it, '
      'and the list row has to show just the start of it without spilling over the time or the unread count. If this '
      'looks fine then long messages are fine.',
  'line one\nline two\nline three\n\nline five after a blank one',
  '**bold** and _italic_ and `code` and ~~struck~~',
  '```\nfn main() {\n    println!("hello from a code block");\n}\n```',
  '> quoting something someone said\nand then answering it',
  '- one\n- two\n- three',
  'link test https://satellite.im',
  'مرحبا بالجميع، هذا اختبار للنص من اليمين إلى اليسار',
  'שלום לכולם, זו בדיקה',
  'こんにちは、テストです', '你好，大家好', '안녕하세요 여러분', 'Привет всем', 'Γεια σας', 'नमस्ते सबको',
  'mixed: hello مرحبا שלום 你好 👋',
  'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  'Z̤͔ͧ̑̓ä͖̭̈̇lͮ̒ͫǧ̗͚̚o̙̔ͮ̇͐̇ text',
  '   spaces around   ',
  '.',
];

/// Signs in to the relay's hub as [keys], giving it ten seconds to come up.
Future<HubCarrier> _connect(NetKeys keys) async {
  final c = HubCarrier(url: hub, signer: KeysSigner(keys));
  await c.start();
  for (var i = 0; i < 400 && c.state.value != CarrierState.up; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
  if (c.state.value != CarrierState.up) {
    await c.stop();
    throw StateError(c.problem ?? 'the relay did not answer');
  }
  return c;
}

/// The circle as its room says it now: the newest manifest a member hands over, or what the link said.
Future<(Circle, CircleRoom)> _circle(HubVoiceRoute route, Circle from, {Duration listen = const Duration(seconds: 3)}) async {
  var circle = from;
  final got = Completer<void>();
  late final CircleRoom room;
  room = CircleRoom(
    circle: circle,
    route: route,
    onManifest: (c, m) {
      final next = c.merged(m);
      if (next != null) {
        circle = next;
        room.circle = next;
      }
      if (!got.isCompleted) got.complete();
    },
  );
  await room.open();
  await got.future.timeout(const Duration(seconds: 12), onTimeout: () {});
  await Future<void>.delayed(listen);
  return (circle, room);
}

/// Runs [work] on each of [items], at most [width] at a time.
Future<void> _pooled<T>(List<T> items, int width, Future<void> Function(T) work) async {
  var next = 0;
  Future<void> lane() async {
    while (next < items.length) {
      await work(items[next++]);
    }
  }

  await Future.wait([for (var i = 0; i < math.min(width, items.length); i++) lane()]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (_) async => null));

  test('test crowd: $doing', () async {
    final saved = _read();
    final people = _people(saved);

    if (doing == 'make') {
      final taken = {for (final p in people) p.name};
      final rng = math.Random.secure();
      final most = _first.toSet().length * _last.toSet().length;
      if (count > most) fail('COUNT $count: the name lists make $most different names at most');
      while (people.length < count) {
        final name = '${_first[rng.nextInt(_first.length)]} ${_last[rng.nextInt(_last.length)]}';
        if (!taken.add(name)) continue;
        people.add(Person(name, NetCrypto.hex(NetKeys.generate().scalar), {}));
      }
      _keep(saved, people);
      stdout.writeln('test-crowd: ${people.length} accounts kept in ${_saved.path}');
      return;
    }

    if (doing == 'list') {
      final seed = Circle.fromLink(saved['link'] as String? ?? '')?.seed;
      for (final (i, p) in people.indexed) {
        stdout.writeln('test-crowd: ${i.toString().padLeft(5)} ${p.name.padRight(28)} ${p.keys.id}${seed != null && p.joined.contains(seed) ? '  joined' : ''}');
      }
      stdout.writeln('test-crowd: ${people.length} accounts${seed == null ? '' : ', ${people.where((p) => p.joined.contains(seed)).length} in the circle'}');
      return;
    }

    final theLink = link.isNotEmpty ? link : saved['link'] as String? ?? '';
    final circleOf = Circle.fromLink(theLink);
    if (circleOf == null) fail('no circle: give LINK, a circle\'s invite link');
    if (link.isNotEmpty) saved['link'] = link;
    final picked = people.sublist(math.min(from, people.length), math.min(to, people.length));
    if (picked.isEmpty) fail('no accounts: DO=make first');

    if (doing == 'join') {
      final wanting = picked.where((p) => !p.joined.contains(circleOf.seed)).toList();
      var done = 0, failed = 0;
      final watch = Stopwatch()..start();
      await _pooled(wanting, pool, (p) async {
        try {
          final carrier = await _connect(p.keys);
          try {
            final (_, room) = await _circle(HubVoiceRoute(carrier), circleOf, listen: const Duration(seconds: 1));
            room.sayJoined(p.name, DateTime.now().millisecondsSinceEpoch);
            await Future<void>.delayed(const Duration(seconds: 2));
            await room.close();
          } finally {
            await carrier.stop();
          }
          p.joined.add(circleOf.seed);
          done++;
          if (done % 10 == 0 || done == wanting.length) {
            _keep(saved, people);
            stdout.writeln('test-crowd: $done of ${wanting.length} joined (${watch.elapsed.inSeconds} s)');
          }
        } catch (e) {
          failed++;
          stdout.writeln('test-crowd: ${p.name} could not join: $e');
        }
      });
      _keep(saved, people);
      stdout.writeln('test-crowd: joined $done, failed $failed, ${people.where((p) => p.joined.contains(circleOf.seed)).length} of ${people.length} in the circle');
      return;
    }

    if (doing == 'chat') {
      final members = picked.where((p) => p.joined.contains(circleOf.seed)).toList();
      if (members.isEmpty) fail('nobody has joined yet: DO=join first');
      // The circle as it stands now, read once by the first member, for its spaces.
      final first = await _connect(members.first.keys);
      final (circle, look) = await _circle(HubVoiceRoute(first), circleOf);
      await look.close();
      await first.stop();
      final space = spaceName.isEmpty ? circle.spaces.firstOrNull : circle.spaces.where((s) => s.name == spaceName).firstOrNull;
      if (space == null) fail('no space "$spaceName" in ${circle.manifest.name}: ${circle.spaces.map((s) => s.name).join(', ')}');
      stdout.writeln('test-crowd: ${members.length} members, $messages messages to "${space.name}" in ${circle.manifest.name}');

      // Up to POOL of them connected at once; whoever speaks next is picked from them.
      final rng = math.Random();
      final talking = (members..shuffle(rng)).take(pool).toList();
      final rooms = <(HubCarrier, HangoutRoom)>[];
      await _pooled(talking, 10, (p) async {
        try {
          final carrier = await _connect(p.keys);
          final chat = HangoutRoom(channel: circle.channelOf(space), route: HubVoiceRoute(carrier), name: p.name, signer: KeysSigner(p.keys), store: MemoryHangoutStore());
          await chat.open();
          rooms.add((carrier, chat));
        } catch (e) {
          stdout.writeln('test-crowd: ${p.name} could not connect: $e');
        }
      });
      if (rooms.isEmpty) fail('none of them could connect');
      var sent = 0;
      for (var i = 0; i < messages; i++) {
        final (_, chat) = rooms[rng.nextInt(rooms.length)];
        if (chat.send(_lines[rng.nextInt(_lines.length)])) sent++;
        await Future<void>.delayed(Duration(milliseconds: gapMs));
      }
      await Future<void>.delayed(const Duration(seconds: 3));
      for (final (carrier, chat) in rooms) {
        await chat.close();
        await carrier.stop();
      }
      _keep(saved, people);
      stdout.writeln('test-crowd: sent $sent of $messages from ${rooms.length} accounts');
      return;
    }
    fail('DO=$doing: make, join, chat or list');
  }, timeout: const Timeout(Duration(hours: 6)));
}
