import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/circles/circle.dart';
import 'package:ghost_messaging/circles/circle_keys.dart';
import 'package:ghost_messaging/circles/circles.dart' show CircleRoom;
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/kept_files_io.dart';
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
/// - storm: every account in FROM..TO that has joined is connected at once (CONNECTING at a time while coming up) and
///   for SECONDS each does something about once in EVERY ms: a message, an answer to a recent one, a message in a
///   thread (a new one, or one going), or an emoji on a recent message. Every 10 s it says how many are connected,
///   what was done, what was heard, and how long messages took from being written to being heard here (p50/p95/max,
///   one clock, so exact). START (seconds since 1970) holds the start till then, for several processes together. For thousands, run several at once over FROM/TO: one Dart process carries a few hundred.
/// - cycle: a few at a time (AT_ONCE, default 5) of USERS accounts from FROM (default 500), taken in turn for SECONDS:
///   each signs in, comes into SPACE asking only for HISTORY minutes of what was said (as an app back after a while),
///   stays STAY seconds doing 4 to 6 things (a message, an answer to a recent one, a word in a thread going or a new
///   one, an emoji), and leaves for the next (Matt, 2026-12-09: "join with just a few bots at a time have them talk
///   reply whatever then login to a different bot and interact with messages reply in open threads etc and cycle
///   through about 500 users over time"). It stops itself where signing in takes over 5 s, or 5 in a row fail.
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
const seconds = int.fromEnvironment('SECONDS', defaultValue: 180);
const everyMs = int.fromEnvironment('EVERY', defaultValue: 60000);
const atOnce = int.fromEnvironment('AT_ONCE', defaultValue: 5);
const stay = int.fromEnvironment('STAY', defaultValue: 60);
const users = int.fromEnvironment('USERS', defaultValue: 500);
const historyMinutes = int.fromEnvironment('HISTORY', defaultValue: 30);
const startAt = int.fromEnvironment('START');
const verbose = bool.fromEnvironment('VERBOSE');
const connecting = int.fromEnvironment('CONNECTING', defaultValue: 50);

File get _saved => File('${Platform.environment['HOME']}/.config/uplink/test-accounts/crowd.json');

Map<String, dynamic> _read() => _saved.existsSync() ? (jsonDecode(_saved.readAsStringSync()) as Map).cast<String, dynamic>() : {};

void _write(Map<String, dynamic> m) {
  _saved.parent.createSync(recursive: true);
  Process.runSync('chmod', ['700', _saved.parent.path]);
  _saved.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(m));
  Process.runSync('chmod', ['600', _saved.path]);
}

/// One account: its name, its key, and the circles (by seed) it has joined.
/// Its id is kept with it: made from the key it takes a curve multiplication, and keeping 4,000 of them each time the
/// file was written held the script still for most of a minute every ten joins.
class Person {
  Person(this.name, this.key, this.joined, [String? id]) : _id = id;
  factory Person.of(Map<String, dynamic> m) => Person(m['name'] as String, m['key'] as String, {...((m['joined'] as List?) ?? const []).cast<String>()}, m['id'] as String?);
  final String name;
  final String key;
  final Set<String> joined;
  late final NetKeys keys = NetKeys.fromScalar(NetCrypto.unhex(key));
  final String? _id;
  String get id => _id ?? keys.id;
  Map<String, dynamic> toJson() => {'name': name, 'id': id, 'key': key, 'joined': joined.toList()};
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
        stdout.writeln('test-crowd: ${i.toString().padLeft(5)} ${p.name.padRight(28)} ${p.id}${seed != null && p.joined.contains(seed) ? '  joined' : ''}');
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
        final t = Stopwatch()..start();
        final steps = <String>[];
        void step(String s) => steps.add('$s ${t.elapsedMilliseconds}');
        try {
          final carrier = await _connect(p.keys).timeout(const Duration(seconds: 20));
          step('up');
          try {
            final (_, room) = await _circle(HubVoiceRoute(carrier), circleOf, listen: const Duration(seconds: 1)).timeout(const Duration(seconds: 30));
            step('circle');
            room.sayJoined(p.name, DateTime.now().millisecondsSinceEpoch);
            await Future<void>.delayed(const Duration(seconds: 2));
            await room.close().timeout(const Duration(seconds: 10), onTimeout: () {});
            step('closed');
          } finally {
            await carrier.stop().timeout(const Duration(seconds: 10), onTimeout: () {});
          }
          if (verbose) stdout.writeln('test-crowd: ${p.name}: ${steps.join(', ')} ms');
          p.joined.add(circleOf.seed);
          done++;
          if (done % 10 == 0 || done == wanting.length) {
            _keep(saved, people);
            stdout.writeln('test-crowd: $done of ${wanting.length} joined (${watch.elapsed.inSeconds} s)');
          }
        } catch (e) {
          failed++;
          stdout.writeln('test-crowd: ${p.name} could not join after ${steps.join(', ')} (${t.elapsedMilliseconds} ms): $e');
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

    if (doing == 'storm') {
      final members = picked.where((p) => p.joined.contains(circleOf.seed)).toList();
      if (members.isEmpty) fail('nobody has joined yet: DO=join first');
      final first = await _connect(members.first.keys);
      final (circle, look) = await _circle(HubVoiceRoute(first), circleOf);
      await look.close();
      await first.stop();
      final space = spaceName.isEmpty ? circle.spaces.firstOrNull : circle.spaces.where((s) => s.name == spaceName).firstOrNull;
      if (space == null) fail('no space "$spaceName" in ${circle.manifest.name}');
      final shard = '$from-${from + members.length}';
      stdout.writeln('test-crowd[$shard]: ${members.length} accounts storm "${space.name}" for $seconds s, each about once in $everyMs ms');

      final rng = math.Random();
      final rooms = <(HubCarrier, HangoutRoom)>[];
      final connectMs = <int>[];
      var connectFailed = 0;
      final watch = Stopwatch()..start();
      final lat = <int>[];
      var heard = 0;
      await _pooled(members, connecting, (p) async {
        final t = Stopwatch()..start();
        try {
          final carrier = await _connect(p.keys);
          final chat = HangoutRoom(channel: circle.channelOf(space), route: HubVoiceRoute(carrier), name: p.name, signer: KeysSigner(p.keys), store: MemoryHangoutStore());
          if (rooms.isEmpty) {
            // The first one here listens for everyone: how long each message took from being written to being heard.
            chat.onFresh = (fresh) {
              final now = DateTime.now().millisecondsSinceEpoch;
              for (final m in fresh) {
                if (m.from == chat.me) continue;
                heard++;
                lat.add(now - m.at);
              }
            };
          }
          await chat.open();
          rooms.add((carrier, chat));
          connectMs.add(t.elapsedMilliseconds);
        } catch (e) {
          connectFailed++;
          if (connectFailed <= 20) stdout.writeln('test-crowd[$shard]: ${p.name} could not connect: $e');
        }
        if ((rooms.length + connectFailed) % 100 == 0) stdout.writeln('test-crowd[$shard]: ${rooms.length} connected, $connectFailed failed (${watch.elapsed.inSeconds} s)');
      });
      int pct(List<int> xs, double q) {
        if (xs.isEmpty) return 0;
        final s = [...xs]..sort();
        return s[math.min(s.length - 1, (q * s.length).floor())];
      }

      stdout.writeln('test-crowd[$shard]: ${rooms.length} connected in ${watch.elapsed.inSeconds} s, $connectFailed failed; connect p50 ${pct(connectMs, .5)} ms, p95 ${pct(connectMs, .95)} ms, max ${pct(connectMs, 1)} ms');
      if (rooms.isEmpty) fail('none of them could connect');

      // Several processes together start at the same moment: START, in seconds since 1970, where given.
      final wait = DateTime.fromMillisecondsSinceEpoch(startAt * 1000).difference(DateTime.now());
      if (startAt > 0 && !wait.isNegative) {
        stdout.writeln('test-crowd[$shard]: waiting ${wait.inSeconds} s for the others');
        await Future<void>.delayed(wait);
      }
      final done = <String, int>{'message': 0, 'reply': 0, 'thread': 0, 'react': 0, 'refused': 0};
      lat.clear();
      heard = 0;
      final end = DateTime.now().add(const Duration(seconds: seconds));
      const emoji = ['👍', '❤️', '😂', '🔥', '🎉', '👀', '🫠', '😮', '🙏', '💯'];
      Future<void> act(HangoutRoom chat) async {
        // Spread out from the start, then about once in EVERY ms each.
        await Future<void>.delayed(Duration(milliseconds: rng.nextInt(everyMs)));
        while (DateTime.now().isBefore(end)) {
          final recent = chat.timeline.length > 30 ? chat.timeline.sublist(chat.timeline.length - 30) : chat.timeline;
          final roll = rng.nextDouble();
          final words = _lines[rng.nextInt(_lines.length)];
          var ok = false;
          String kind;
          if (roll < .45 || recent.isEmpty) {
            kind = 'message';
            ok = chat.send(words);
          } else if (roll < .65) {
            kind = 'reply';
            ok = chat.send(words, reply: SpaceReply.of(recent[rng.nextInt(recent.length)]));
          } else if (roll < .80) {
            kind = 'thread';
            final roots = chat.threads.keys.toList();
            final root = roots.isNotEmpty && rng.nextBool() ? roots[rng.nextInt(roots.length)] : recent[rng.nextInt(recent.length)].id;
            ok = chat.send(words, thread: root);
          } else {
            kind = 'react';
            ok = chat.react(recent[rng.nextInt(recent.length)], emoji[rng.nextInt(emoji.length)]);
          }
          done[ok ? kind : 'refused'] = done[ok ? kind : 'refused']! + 1;
          await Future<void>.delayed(Duration(milliseconds: everyMs ~/ 2 + rng.nextInt(everyMs)));
        }
      }

      final ticker = Timer.periodic(const Duration(seconds: 10), (_) {
        final up = rooms.where((r) => r.$1.state.value == CarrierState.up).length;
        stdout.writeln('test-crowd[$shard]: ${watch.elapsed.inSeconds} s, $up/${rooms.length} up, did $done, heard $heard, '
            'latency p50 ${pct(lat, .5)} ms p95 ${pct(lat, .95)} ms max ${pct(lat, 1)} ms');
      });
      await Future.wait([for (final (_, chat) in rooms) act(chat)]);
      await Future<void>.delayed(const Duration(seconds: 10));
      ticker.cancel();
      stdout.writeln('test-crowd[$shard]: done: ${rooms.length} accounts did $done; heard $heard, latency p50 ${pct(lat, .5)} ms p95 ${pct(lat, .95)} ms p99 ${pct(lat, .99)} ms max ${pct(lat, 1)} ms');
      await _pooled(rooms, 50, (r) async {
        await r.$2.close();
        await r.$1.stop();
      });
      return;
    }

    if (doing == 'cycle' || doing == 'look') {
      final members = picked.where((p) => p.joined.contains(circleOf.seed)).take(users).toList();
      if (members.isEmpty) fail('nobody has joined yet: DO=join first');
      final first = await _connect(members.first.keys);
      final (circle, look) = await _circle(HubVoiceRoute(first), circleOf);
      await look.close();
      await first.stop();
      stdout.writeln('test-crowd: ${circle.manifest.name}: key epoch ${circle.manifest.keyEpoch}, signed ${circle.manifest.isSigned}, spaces ${circle.spaces.map((s) => s.name).toList()}');
      if (doing == 'look') return;
      final space = spaceName.isEmpty ? circle.spaces.firstOrNull : circle.spaces.where((s) => s.name == spaceName).firstOrNull;
      if (space == null) fail('no space "$spaceName" in ${circle.manifest.name}');
      stdout.writeln('test-crowd: cycle: ${members.length} accounts, $atOnce at a time, $stay s each, for $seconds s in "${space.name}"');
      final rng = math.Random();
      final end = DateTime.now().add(const Duration(seconds: seconds));
      final signIns = <int>[], opens = <int>[], lat = <int>[];
      final done = <String, int>{'message': 0, 'reply': 0, 'thread': 0, 'new thread': 0, 'react': 0, 'refused': 0};
      final keysDir = '${Platform.environment['HOME']}/.config/uplink/test-accounts/circle-keys';
      final keyWaits = <int>[];
      var keyed = 0;
      var sessions = 0, failed = 0, failedInARow = 0, history = 0, heard = 0, next = 0;
      String? stopped;
      int pct(List<int> xs, double q) {
        if (xs.isEmpty) return 0;
        final s = [...xs]..sort();
        return s[math.min(s.length - 1, (q * s.length).floor())];
      }

      List<int> last(List<int> xs, int n) => xs.length > n ? xs.sublist(xs.length - n) : xs;
      const emoji = ['👍', '❤️', '😂', '🔥', '🎉', '👀', '🫠', '😮', '🙏', '💯'];
      final watch = Stopwatch()..start();
      final ticker = Timer.periodic(const Duration(seconds: 30), (_) {
        stdout.writeln('test-crowd: ${watch.elapsed.inSeconds} s, $sessions sessions ($failed failed), did $done, history $history, heard live $heard, keys handed $keyed (p50 ${pct(keyWaits, .5)} ms); '
            'sign-in p50 ${pct(last(signIns, 50), .5)} ms p95 ${pct(last(signIns, 50), .95)} ms, in the space p50 ${pct(last(opens, 50), .5)} ms, '
            'latency p50 ${pct(last(lat, 200), .5)} ms p95 ${pct(last(lat, 200), .95)} ms');
      });

      Future<void> lane() async {
        while (DateTime.now().isBefore(end) && stopped == null) {
          final p = members[next++ % members.length];
          final t = Stopwatch()..start();
          HubCarrier? carrier;
          HangoutRoom? chat;
          CircleRoom? room;
          try {
            carrier = await _connect(p.keys).timeout(const Duration(seconds: 20));
            signIns.add(t.elapsedMilliseconds);
            final since = DateTime.now().subtract(const Duration(minutes: historyMinutes)).millisecondsSinceEpoch;
            carrier.recallJoinedAt = (_) => since;
            final joined = DateTime.now().millisecondsSinceEpoch;
            // The circle's newest key, as an app holds it: kept per account, asked for in the circle's room once, handed
            // by a member's device that holds it (Break Uplink has its own key since its owner made one, and an app
            // drops what is sealed under the seed's old key alone).
            final keys = CircleKeys(secrets: FilesFsStore(Directory('$keysDir/${p.id}')..createSync(recursive: true)), device: p.id.substring(0, 32));
            await keys.load();
            keys.hint(circle.seed, circle.manifest.keyEpoch);
            final hadKey = !keys.lacking(circle.seed);
            final route = HubVoiceRoute(carrier);
            final r = room = CircleRoom(circle: circle, route: route, onManifest: (_, _) {}, keys: keys, signerOf: () => KeysSigner(p.keys));
            final k = Stopwatch()..start();
            await r.open().timeout(const Duration(seconds: 20));
            while (keys.lacking(circle.seed) && k.elapsed < const Duration(seconds: 30)) {
              await Future<void>.delayed(const Duration(milliseconds: 250));
            }
            if (keys.lacking(circle.seed)) throw StateError('no key handed in 30 s');
            if (!hadKey) {
              keyed++;
              keyWaits.add(k.elapsedMilliseconds);
            }
            final c = chat = HangoutRoom(channel: circle.channelOf(space), route: route, name: p.name, signer: KeysSigner(p.keys), store: MemoryHangoutStore())..circleKeys = keys;
            c.onFresh = (fresh) {
              final now = DateTime.now().millisecondsSinceEpoch;
              for (final m in fresh) {
                if (m.from == c.me) continue;
                if (m.at < joined) {
                  history++;
                } else {
                  heard++;
                  lat.add(now - m.at);
                }
              }
            };
            final o = Stopwatch()..start();
            await c.open().timeout(const Duration(seconds: 20));
            opens.add(o.elapsedMilliseconds);
            sessions++;
            failedInARow = 0;
            // A moment to be handed what was said, then 4 to 6 things over the stay.
            await Future<void>.delayed(const Duration(seconds: 3));
            final acts = 4 + rng.nextInt(3);
            for (var i = 0; i < acts && stopped == null; i++) {
              final recent = c.timeline.length > 30 ? c.timeline.sublist(c.timeline.length - 30) : c.timeline;
              final roots = c.threads.keys.toList();
              final words = _lines[rng.nextInt(_lines.length)];
              final roll = rng.nextDouble();
              String kind;
              bool ok;
              if (roll < .30 || recent.isEmpty) {
                kind = 'message';
                ok = c.send(words);
              } else if (roll < .55) {
                kind = 'reply';
                ok = c.send(words, reply: SpaceReply.of(recent[rng.nextInt(recent.length)]));
              } else if (roll < .80) {
                // In a thread going where there is one, now and then a new one.
                final open = roots.isNotEmpty && rng.nextDouble() < .8;
                kind = open ? 'thread' : 'new thread';
                ok = c.send(words, thread: open ? roots[rng.nextInt(roots.length)] : recent[rng.nextInt(recent.length)].id);
              } else {
                kind = 'react';
                ok = c.react(recent[rng.nextInt(recent.length)], emoji[rng.nextInt(emoji.length)]);
              }
              done[ok ? kind : 'refused'] = done[ok ? kind : 'refused']! + 1;
              await Future<void>.delayed(Duration(milliseconds: (stay * 1000 ~/ acts) ~/ 2 + rng.nextInt(stay * 1000 ~/ acts)));
            }
          } catch (e) {
            failed++;
            failedInARow++;
            stdout.writeln('test-crowd: ${p.name} could not take part: $e');
            if (failedInARow >= 5) stopped = '5 in a row could not take part';
          } finally {
            await chat?.close().timeout(const Duration(seconds: 10), onTimeout: () {});
            await room?.close().timeout(const Duration(seconds: 10), onTimeout: () {});
            await carrier?.stop().timeout(const Duration(seconds: 10), onTimeout: () {});
          }
          final recentSignIns = last(signIns, 10);
          if (recentSignIns.length >= 10 && pct(recentSignIns, .5) > 5000) stopped = 'signing in took over 5 s (p50 of the last 10)';
        }
      }

      await Future.wait([
        for (var i = 0; i < atOnce; i++)
          Future<void>.delayed(Duration(milliseconds: i * (stay * 1000 ~/ atOnce)), lane),
      ]);
      ticker.cancel();
      stdout.writeln('test-crowd: cycle ${stopped == null ? 'done' : 'STOPPED: $stopped'}: $sessions sessions ($failed failed) of ${math.min(next, members.length)} accounts, did $done; '
          'history handed $history, heard live $heard; sign-in p50 ${pct(signIns, .5)} ms p95 ${pct(signIns, .95)} ms max ${pct(signIns, 1)} ms; '
          'in the space p50 ${pct(opens, .5)} ms p95 ${pct(opens, .95)} ms; latency p50 ${pct(lat, .5)} ms p95 ${pct(lat, .95)} ms max ${pct(lat, 1)} ms');
      return;
    }
    fail('DO=$doing: make, join, chat, storm, cycle or list');
  }, timeout: const Timeout(Duration(hours: 6)));
}
