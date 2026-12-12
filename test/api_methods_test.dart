import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/api/api.dart';
import 'package:ghost_messaging/api/methods.dart';
import 'package:ghost_messaging/api/remote.dart';
import 'package:ghost_messaging/api/server.dart';
import 'package:ghost_messaging/app_state.dart';
import 'package:ghost_messaging/inbox/inbox.dart';
import 'package:ghost_messaging/ui/settings_panes.dart' show appVersion;

/// The API's methods as a client sees them (lib/api/methods.dart; tool/ghost-api.mjs and anything else written against
/// them): what each asks of the phone underneath, and the field names of what it answers, which clients read by name.
/// The registry's checks, the token and the relay link themselves are test/api_test.dart's; plugins in development are
/// test/api_plugins_dev_test.dart's. The phone is stood in for by its method channel, the other networks by [_Net].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final app = AppState();
  final asked = <MethodCall>[];
  final answers = <String, Object? Function(Object? args)>{};
  final net = _Net();

  setUpAll(() {
    // Real sockets for the server and relay tests: the test binding answers every HTTP request with 400 otherwise.
    HttpOverrides.global = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ghost_messaging/sms'), (call) async {
      asked.add(call);
      return answers[call.method]?.call(call.arguments);
    });
    Inbox.instance = Inbox.of([net, _Net(id: 'signal', name: 'Signal', ready: false)]);
    Api.instance.registerAll(appMethods(app));
  });

  tearDownAll(() => Inbox.instance = null);

  setUp(() {
    asked.clear();
    answers.clear();
    net.done.clear();
  });

  /// [method] called as a client calls it: the answer as JSON would carry it.
  Future<Map<String, Object?>> call(String method, [Map<String, Object?> params = const {}]) async {
    final answer = await Api.instance.answer({'method': method, 'params': params, 'id': 1}, via: 'here');
    // What goes over HTTP or the relay must be JSON as it is.
    return jsonDecode(jsonEncode(answer)) as Map<String, Object?>;
  }

  Object? result(Map<String, Object?> answer) {
    expect(answer['ok'], isTrue, reason: '$answer');
    return answer['result'];
  }

  String? errorCode(Map<String, Object?> answer) => (answer['error'] as Map?)?['code'] as String?;

  /// The arguments the phone was asked [method] with.
  Map? argsOf(String method) => asked.lastWhere((c) => c.method == method).arguments as Map?;

  final maya = {'address': '+15555550100', 'name': 'Maya'};
  final at = DateTime.utc(2026, 12, 11, 9, 30);

  group('the documentation', () {
    test('every example Settings › API fills a method\'s test area with passes that method\'s own checks', () {
      for (final m in Api.instance.methods) {
        final example = m.example;
        if (example == null) continue;
        final declared = {for (final p in m.params) p.name: p};
        for (final e in example.entries) {
          expect(declared.keys, contains(e.key), reason: '${m.name}\'s example names "${e.key}", which it does not take');
          final fits = switch (declared[e.key]!.type) {
            'string' => e.value is String,
            'int' => e.value is int,
            'bool' => e.value is bool,
            'list' => e.value is List,
            'object' => e.value is Map,
            _ => true,
          };
          expect(fits, isTrue, reason: '${m.name}\'s example gives ${e.key} as ${e.value.runtimeType}, not ${declared[e.key]!.type}');
        }
        for (final p in m.params.where((p) => p.required)) {
          expect(example.keys, contains(p.name), reason: '${m.name}\'s example leaves out "${p.name}", which it needs');
        }
      }
    });

    test('what sends, deletes or changes the person\'s choices is marked, so Settings asks first; reading is not', () {
      for (final name in ['messages.send', 'messages.delete', 'conversations.delete', 'app.prefs.set', 'networks.send', 'networks.reply', 'networks.changeGroup']) {
        expect(Api.instance.method(name)!.danger, isTrue, reason: name);
      }
      for (final name in ['conversations.list', 'conversations.messages', 'app.info', 'networks.chats', 'friends.list', 'net.status', 'api.ping']) {
        expect(Api.instance.method(name)!.danger, isFalse, reason: name);
      }
    });

    test('the methods are grouped by the word before their dot, and described as the docs page lists them', () {
      expect(Api.instance.groups, containsAll(['api', 'app', 'conversations', 'messages', 'contacts', 'presence', 'plugins', 'filters', 'networks', 'friends', 'net', 'ui']));
      final names = [for (final m in Api.instance.methods) m.name];
      expect(names, orderedEquals([...names]..sort()), reason: 'listed in order of name');
      final described = Api.instance.method('conversations.get')!.toJson();
      expect(described['group'], 'conversations');
      expect((described['params'] as List).single, {'name': 'thread', 'type': 'int', 'doc': 'The conversation\'s number (conversations.list gives them).', 'required': true, 'example': 4});
    });
  });

  group('the app', () {
    test('app.info: the version, the device, whether it is the texting app, and only the networks that can be used', () async {
      answers['status'] = (_) => {'isDefault': false, 'bridge': true, 'sms': true};
      final info = result(await call('app.info')) as Map;
      expect(info['version'], appVersion);
      expect(info['platform'], Platform.operatingSystem);
      expect(info['defaultSms'], isTrue, reason: 'beside Google Messages, with its notifications and texts, counts');
      expect(info['networks'], [
        {'id': 'telegram', 'name': 'Telegram', 'state': 'ready', 'account': '@me'},
        {'id': 'signal', 'name': 'Signal', 'state': 'signedOut', 'account': null},
      ]);
    });

    test('app.prefs: one choice by its key, all of them under a prefix, and one set as Settings would', () async {
      expect(errorCode(await call('app.prefs.set', {'key': 'sounds'})), 'bad_params');
      expect(result(await call('app.prefs.set', {'key': 'api_test_sounds', 'value': 'off'})), isNull);
      expect(app.choice('api_test_sounds', ''), 'off');
      expect(result(await call('app.prefs.get', {'key': 'api_test_sounds'})), {'api_test_sounds': 'off'});
      app.set('api_test_other', 'on');
      expect(result(await call('app.prefs.get', {'prefix': 'api_test_'})), {'api_test_sounds': 'off', 'api_test_other': 'on'});
      expect(result(await call('app.prefs.get', {'key': 'never_set'})), {'never_set': ''});
    });

    test('app.log: the newest lines first, as many as asked for', () async {
      answers['devLogRead'] = (_) => {'lines': ['one', 'two', 'three', 'four'], 'report': ''};
      expect(result(await call('app.log', {'limit': 2})), ['four', 'three']);
      expect(argsOf('devLogRead'), {'version': appVersion});
      expect(result(await call('app.log')), ['four', 'three', 'two', 'one']);
    });

    test('app.update: where the app\'s own update stands, in the fields clients read', () async {
      answers['update'] = (_) => {'phase': 'downloading', 'current': '0.13.60', 'available': '0.13.61', 'progress': 0.5, 'auto': true, 'source': 'hub'};
      final u = result(await call('app.update')) as Map;
      expect(u.keys, containsAll(['phase', 'current', 'available', 'progress', 'error', 'auto', 'source']));
      expect([u['phase'], u['current'], u['available'], u['progress']], ['downloading', '0.13.60', '0.13.61', 0.5]);
    });
  });

  group('conversations of texts', () {
    Map<String, Object?> conversation(int id, {bool group = false}) => {
          'id': id,
          'date': at.millisecondsSinceEpoch,
          'people': [maya, if (group) {'address': '+15555550101'}],
          'snippet': 'Still on for 7?',
          'unread': true,
          'pinned': id == 4,
          'archived': false,
          'muted': false,
          'error': false,
        };

    test('conversations.list: a page from where asked, each in the API\'s own field names, and where the next starts', () async {
      answers['conversationsPage'] = (_) => {'items': [conversation(4), conversation(9, group: true)], 'next': 30};
      final page = result(await call('conversations.list', {'limit': 10, 'offset': 20, 'archived': true})) as Map;
      expect(argsOf('conversationsPage'), {'limit': 10, 'offset': 20, 'pinned': false, 'archived': true});
      expect(page['next'], 30);
      final first = (page['items'] as List).first as Map;
      expect(first, {
        'thread': 4,
        'date': at.toLocal().toIso8601String(),
        'people': [maya],
        'snippet': 'Still on for 7?',
        'unread': true,
        'archived': false,
        'pinned': true,
        'muted': false,
        'error': false,
        'group': false,
      });
      expect(((page['items'] as List).last as Map)['group'], isTrue, reason: 'two people besides you is a group');
      // Nothing asked: the first fifty, not archived.
      await call('conversations.list');
      expect(argsOf('conversationsPage'), {'limit': 50, 'offset': 0, 'pinned': false, 'archived': false});
    });

    test('conversations.get: one by its number, or null where it is gone', () async {
      answers['conversation'] = (args) => (args as Map)['thread'] == 4 ? conversation(4) : null;
      expect((result(await call('conversations.get', {'thread': 4})) as Map)['thread'], 4);
      expect(result(await call('conversations.get', {'thread': 5})), isNull);
      expect(errorCode(await call('conversations.get', {'thread': 'four'})), 'bad_params');
    });

    test('conversations.messages: each with its state and attachments, and the extras only where a message has them', () async {
      answers['messages'] = (_) => [
            {'id': 1, 'kind': 'sms', 'address': '+15555550100', 'body': 'hi', 'date': at.millisecondsSinceEpoch, 'outgoing': false, 'state': 'received'},
            {
              'id': 2,
              'kind': 'mms',
              'address': '+15555550100',
              'body': '',
              'date': at.millisecondsSinceEpoch,
              'outgoing': true,
              'state': 'failed',
              'parts': [{'id': 77, 'type': 'image/jpeg', 'name': 'cake.jpg'}],
              'why': 'No mobile data',
              'via': 'net',
              'reactions': ['❤️'],
              'read': false,
            },
          ];
      final list = result(await call('conversations.messages', {'thread': 4})) as List;
      expect(argsOf('messages'), {'thread': 4, 'limit': 100});
      expect(list.first, {'id': 1, 'kind': 'sms', 'address': '+15555550100', 'body': 'hi', 'date': at.toLocal().toIso8601String(), 'outgoing': false, 'state': 'received', 'read': true, 'attachments': []});
      final picture = list.last as Map;
      expect(picture['attachments'], [{'id': 77, 'type': 'image/jpeg', 'name': 'cake.jpg'}]);
      expect([picture['why'], picture['via'], picture['reactions'], picture['read']], ['No mobile data', 'net', ['❤️'], false]);
    });

    test('changing a conversation asks the phone for exactly that change', () async {
      answers['threadFor'] = (_) => 12;
      answers['draft'] = (_) => 'half written';
      expect(result(await call('conversations.threadFor', {'addresses': ['+15555550100', 15555550101]})), 12);
      expect(argsOf('threadFor'), {'addresses': ['+15555550100', '15555550101']}, reason: 'a number given as a number is a number written out');
      await call('conversations.markRead', {'thread': 4});
      expect(argsOf('markRead'), {'thread': 4});
      await call('conversations.archive', {'thread': 4, 'archived': true});
      expect(argsOf('archive'), {'thread': 4, 'archived': true});
      await call('conversations.pin', {'thread': 4, 'on': true});
      expect(argsOf('threadFlag'), {'name': 'pinned', 'thread': 4, 'on': true});
      await call('conversations.mute', {'thread': 4, 'on': false});
      expect(argsOf('threadFlag'), {'name': 'muted', 'thread': 4, 'on': false});
      await call('conversations.rename', {'thread': 4, 'name': 'Weekend crew'});
      expect(argsOf('threadName'), {'thread': 4, 'name': 'Weekend crew'});
      await call('conversations.delete', {'thread': 4});
      expect(argsOf('deleteThread'), {'thread': 4});
      expect(errorCode(await call('conversations.archive', {'thread': 4})), 'bad_params', reason: 'archived is needed');
    });

    test('conversations.draft reads the draft, and sets it first only where words are given', () async {
      answers['draft'] = (_) => 'half written';
      expect(result(await call('conversations.draft', {'thread': 4})), 'half written');
      expect(asked.where((c) => c.method == 'setDraft'), isEmpty);
      await call('conversations.draft', {'thread': 4, 'text': ''});
      expect(argsOf('setDraft'), {'thread': 4, 'text': ''}, reason: 'empty words clear it');
    });
  });

  group('sending and the rest of the phone', () {
    test('messages.send sends to every address and answers the conversation it went into', () async {
      answers['send'] = (_) => 31;
      expect(result(await call('messages.send', {'addresses': ['+15555550100'], 'body': 'Sent from the API'})), 31);
      expect(argsOf('send'), {'addresses': ['+15555550100'], 'body': 'Sent from the API', 'attachments': []});
      expect(errorCode(await call('messages.send', {'addresses': '+15555550100', 'body': 'x'})), 'bad_params', reason: 'addresses is a list');
    });

    test('messages.delete deletes the one message of that kind and id', () async {
      await call('messages.delete', {'kind': 'mms', 'id': 1234});
      expect(argsOf('deleteMessage'), {'kind': 'mms', 'id': 1234});
    });

    test('contacts.get says who a number is, as the contacts have them', () async {
      answers['contact'] = (args) => {'address': (args as Map)['address'], 'name': 'Maya', 'photo': 'content://x'};
      expect(result(await call('contacts.get', {'address': '+15555550100'})), maya, reason: 'the address and name, not the photo\'s address on the phone');
    });

    test('presence.get of someone nobody knows is null, not an error', () async {
      expect(result(await call('presence.get', {'address': '+15555550199'})), isNull);
    });

    test('a call the phone itself refuses is a failure in its own words', () async {
      answers['send'] = (_) => throw PlatformException(code: 'no_sim', message: 'No SIM card');
      final answer = await call('messages.send', {'addresses': ['+1'], 'body': 'x'});
      expect(errorCode(answer), 'failed');
      expect((answer['error'] as Map)['message'], contains('No SIM card'));
    });
  });

  group('the other networks', () {
    test('networks.list: each with its state and account, and how many chats only where signed in', () async {
      expect(result(await call('networks.list')), [
        {'id': 'telegram', 'name': 'Telegram', 'state': 'ready', 'account': '@me', 'chats': 2},
        {'id': 'signal', 'name': 'Signal', 'state': 'signedOut', 'account': null, 'chats': 0},
      ]);
    });

    test('a network that isn\'t one is not found, and one not signed in is said to be so', () async {
      final none = await call('networks.chats', {'network': 'myspace'});
      expect(errorCode(none), 'not_found');
      final out = await call('networks.chats', {'network': 'signal'});
      expect(errorCode(out), 'failed');
      expect((out['error'] as Map)['message'], 'Signal is not signed in.');
    });

    test('networks.chats: newest first, as many as asked for, in the fields clients read', () async {
      final chats = result(await call('networks.chats', {'network': 'telegram', 'limit': 1})) as List;
      expect(chats, [
        {'network': 'telegram', 'chat': 'g1', 'title': 'Weekend crew', 'date': DateTime(2026, 12, 9, 12).toIso8601String(), 'snippet': 'tent is packed', 'unread': 2, 'group': true, 'muted': false, 'lastFromMe': false, 'stranger': false},
      ]);
    });

    test('networks.messages loads the chat from the network first, then answers what it holds', () async {
      final messages = result(await call('networks.messages', {'network': 'telegram', 'chat': 'g1'})) as List;
      expect(net.done.first, 'load g1');
      expect(messages.single, {
        'id': 'm1',
        'text': 'Who has the tent?',
        'date': DateTime(2026, 12, 9, 11).toIso8601String(),
        'mine': false,
        'sender': 'Jo',
        'state': 'sent',
        'media': [{'kind': 'photo', 'fileId': 5, 'name': 'tent.jpg'}],
        'reactions': [{'emoji': '👍', 'count': 2, 'mine': true}],
        'replyTo': 'm0',
      });
    });

    test('sending, replying, reacting and reading go to the chat named, with the words given', () async {
      await call('networks.send', {'network': 'telegram', 'chat': 'g1', 'text': 'I do'});
      await call('networks.reply', {'network': 'telegram', 'chat': 'g1', 'message': 'm1', 'text': 'Me'});
      await call('networks.react', {'network': 'telegram', 'chat': 'g1', 'message': 'm1', 'emoji': '🔥'});
      await call('networks.react', {'network': 'telegram', 'chat': 'g1', 'message': 'm1', 'emoji': '🔥', 'remove': true});
      await call('networks.markRead', {'network': 'telegram', 'chat': 'g1'});
      expect(net.done, ['send g1 I do', 'reply g1 m1 Me', 'react g1 m1 🔥 false', 'react g1 m1 🔥 true', 'read g1']);
    });

    test('networks.group: the group in full, and what this account may change of it', () async {
      final g = result(await call('networks.group', {'network': 'telegram', 'chat': 'g1'})) as Map;
      expect(g['title'], 'Weekend crew');
      expect(g['people'], [
        {'id': '1', 'name': 'Jo', 'number': null, 'admin': true, 'owner': true, 'me': false},
        {'id': '3', 'name': 'Me', 'number': '15550001111', 'admin': false, 'owner': false, 'me': true},
      ]);
      expect(g['can'], {'editInfo': true, 'addPeople': true, 'removePeople': false, 'setAdmins': false, 'changeRules': false});
      expect(result(await call('networks.group', {'network': 'telegram', 'chat': 'nope'})), isNull);
    });

    test('networks.changeGroup hands every kind of change over, ids as words', () async {
      await call('networks.changeGroup', {
        'network': 'telegram',
        'chat': 'g1',
        'change': {'title': 'New name', 'timer': 3600, 'add': [7, '8'], 'remove': ['9'], 'announcementsOnly': true},
      });
      final change = net.changes.single;
      expect([change.title, change.description, change.timer, change.add, change.remove, change.admin, change.announcementsOnly], ['New name', null, 3600, ['7', '8'], ['9'], <String>[], true]);
    });
  });

  group('our own system and the screen', () {
    test('friends.list and net.status answer before anyone is added or anything connected', () async {
      expect(result(await call('friends.list')), isA<List>());
      final status = result(await call('net.status')) as Map;
      expect(status.keys, containsAll(['id', 'hub', 'hubState', 'routes', 'peers', 'error']));
      expect(status['hub'], startsWith('wss://'));
    });

    test('with no screen open, every ui method fails saying so rather than throwing anywhere else', () async {
      for (final (name, params) in [
        ('ui.openSettings', <String, Object?>{'section': 'api'}),
        ('ui.compose', <String, Object?>{'body': 'hi'}),
        ('ui.home', <String, Object?>{}),
        ('ui.toast', <String, Object?>{'text': 'hello'}),
        ('ui.openChat', <String, Object?>{'network': 'telegram', 'chat': 'g1'}),
      ]) {
        final answer = await call(name, params);
        expect(errorCode(answer), 'failed', reason: name);
        expect((answer['error'] as Map)['message'], 'The app\'s screens are not open.', reason: name);
      }
      answers['conversation'] = (_) => null;
      expect(errorCode(await call('ui.openConversation', {'thread': 4})), 'failed');
    });
  });

  group('what the API answers with', () {
    test('anything a method answers becomes JSON: dates as ISO words, sets as lists, the rest by its words', () {
      expect(jsonSafe({'at': DateTime.utc(2026, 1, 2), 'ids': {3, 1}, 7: Duration.zero, 'nested': [null, true, 1.5]}), {
        'at': '2026-01-02T00:00:00.000Z',
        'ids': [3, 1],
        '7': '0:00:00.000000',
        'nested': [null, true, 1.5],
      });
      expect(prettyJson({'a': 1}), '{\n  "a": 1\n}');
      expect(jsonDecodeObject('{"text": "x"}'), {'text': 'x'});
      expect(() => jsonDecodeObject('[1]'), throwsFormatException);
      expect(() => jsonDecodeObject('nope'), throwsFormatException);
    });

    test('a request without a method, or with params that are not an object, is answered rather than thrown', () async {
      expect(await Api.instance.answer({'id': 3}, via: 'here'), {'id': 3, 'ok': false, 'error': {'code': 'bad_params', 'message': '"method" is needed'}});
      expect(await Api.instance.answer({'method': 'api.ping', 'params': 'nonsense'}, via: 'here'), {'ok': true, 'result': {'pong': true, 'version': Api.version}});
    });

    test('the log of calls keeps the newest fifty, newest first', () async {
      for (var i = 0; i < 60; i++) {
        await Api.instance.call('api.ping', const {});
      }
      await expectLater(Api.instance.call('nope', const {}), throwsA(isA<ApiError>()));
      expect(Api.instance.calls.value, hasLength(50));
      expect(Api.instance.calls.value.first.method, 'nope');
      expect(Api.instance.calls.value.first.error, 'no such method');
      expect(Api.instance.calls.value[1].ok, isTrue);
    });
  });

  group('over HTTP, the edges', () {
    late HttpClient http;
    late String base;
    late String token;
    final served = AppState()
      ..set('api_local', 'on')
      ..set('api_port', '0');

    setUp(() async {
      await ApiServer.instance.apply(served);
      base = 'http://${ApiServer.instance.addresses.value!.first}';
      token = ApiServer.token(served);
      http = HttpClient();
    });

    tearDown(() async {
      http.close(force: true);
      await ApiServer.instance.stop();
    });

    Future<(int, String)> ask(String method, String path, {String? body, bool auth = true}) async {
      final r = await http.openUrl(method, Uri.parse('$base$path'));
      if (auth) r.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (body != null) r.write(body);
      final res = await r.close();
      return (res.statusCode, await utf8.decoder.bind(res).join());
    }

    test('the root says how to start, without the token; everything else is under /api', () async {
      final (s1, b1) = await ask('GET', '/', auth: false);
      expect(s1, 200);
      expect(b1, contains('GET /api'));
      final (s2, b2) = await ask('GET', '/elsewhere');
      expect(s2, 404);
      expect(jsonDecode(b2), {'ok': false, 'error': {'code': 'not_found', 'message': 'Everything is under /api.'}});
    });

    test('one method\'s documentation by GET, and a method that isn\'t one is 404', () async {
      final (s1, b1) = await ask('GET', '/api/conversations.get');
      expect(s1, 200);
      expect(((jsonDecode(b1) as Map)['result'] as Map)['name'], 'conversations.get');
      final (s2, b2) = await ask('GET', '/api/nope.nothing');
      expect(s2, 404);
      expect(((jsonDecode(b2) as Map)['error'] as Map)['code'], 'not_found');
      final (s3, _) = await ask('POST', '/api/nope.nothing', body: '{}');
      expect(s3, 404);
    });

    test('a body that is not JSON, or not an object, is 400; another verb is 405; a method that fails is 500', () async {
      expect((await ask('POST', '/api/api.ping', body: 'not json')).$1, 400);
      expect((await ask('POST', '/api/api.ping', body: '[1, 2]')).$1, 400);
      expect((await ask('PUT', '/api/api.ping', body: '{}')).$1, 405);
      expect((await ask('POST', '/api/api.ping')).$1, 200, reason: 'no body is no parameters');
      answers['send'] = (_) => throw PlatformException(code: 'x', message: 'radio off');
      final (s, b) = await ask('POST', '/api/messages.send', body: jsonEncode({'addresses': ['+1'], 'body': 'x'}));
      expect(s, 500);
      expect(((jsonDecode(b) as Map)['error'] as Map)['code'], 'failed');
    });

    test('a changed port serves again on the new one, and off stops it', () async {
      final was = ApiServer.instance.addresses.value!.first;
      await ApiServer.instance.apply(served);
      expect(ApiServer.instance.addresses.value!.first, was, reason: 'nothing changed: the same server');
      final busy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(busy.close);
      final other = AppState()
        ..set('api_local', 'on')
        ..set('api_port', '${busy.port}');
      await ApiServer.instance.apply(other);
      expect(ApiServer.instance.addresses.value, isNull);
      expect(ApiServer.instance.problem.value, startsWith('Couldn\'t serve the API on port ${busy.port}'));
      other.set('api_local', 'off');
      await ApiServer.instance.apply(other);
      expect(ApiServer.instance.addresses.value, isNull);
    });

    test('the token is made once, long enough, and kept', () {
      final fresh = AppState();
      final t = ApiServer.token(fresh);
      expect(t.length, greaterThanOrEqualTo(32));
      expect(ApiServer.token(fresh), t);
      expect(ApiServer.port(AppState()), ApiServer.defaultPort);
      expect(ApiServer.on(AppState()), isFalse, reason: 'off until turned on');
    });
  });

  group('through the relay, the edges', () {
    tearDown(() async {
      final off = AppState()..set('api_remote', 'off');
      await ApiRemote.instance.apply(off);
      ApiRemote.relayOverride = null;
    });

    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 250 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    test('the relay is the hub\'s own server, at /relay', () {
      expect(ApiRemote.relayBase(), allOf(startsWith('wss://'), endsWith('/relay')));
    });

    test('a relay that refuses the link says why', () async {
      final relay = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => relay.close(force: true));
      relay.listen((r) async {
        final ws = await WebSocketTransformer.upgrade(r);
        ws.listen((_) => ws.add(jsonEncode({'ok': false, 'err': 'too many links'})));
      });
      ApiRemote.relayOverride = 'ws://127.0.0.1:${relay.port}/relay';
      await ApiRemote.instance.apply(AppState()..set('api_remote', 'on'));
      await until(() => ApiRemote.instance.state.value.startsWith('The relay'));
      expect(ApiRemote.instance.state.value, 'The relay refused the link: too many links');
    });

    test('a relay that can\'t be reached is tried again, and says when', () async {
      final gone = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = gone.port;
      await gone.close();
      ApiRemote.relayOverride = 'ws://127.0.0.1:$port/relay';
      await ApiRemote.instance.apply(AppState()..set('api_remote', 'on'));
      await until(() => ApiRemote.instance.state.value.startsWith('Not connected'));
      expect(ApiRemote.instance.state.value, allOf(startsWith('Not connected ('), endsWith('trying again in 4 s')));
      // Turned off, it is off at once, and nothing is tried again.
      await ApiRemote.instance.apply(AppState()..set('api_remote', 'off'));
      expect(ApiRemote.instance.state.value, 'off');
    });

    test('the connection string is made once and kept, and a new one replaces it', () {
      final fresh = AppState();
      final c = ApiRemote.connection(fresh);
      expect(c, startsWith('ghostapi1:'));
      expect(ApiRemote.connection(fresh), c);
      ApiRemote.newConnection(fresh);
      expect(ApiRemote.connection(fresh), isNot(c));
    });
  });
}

/// A network signed in (or not, by [ready]) with two chats, one message, and a group, noting what it is asked to do.
class _Net extends InboxNetwork {
  _Net({this.id = 'telegram', this.name = 'Telegram', this.ready = true});
  @override
  final String id;
  @override
  final String name;
  final bool ready;
  final done = <String>[];
  final changes = <GroupChange>[];

  @override
  InboxState get state => ready ? InboxState.ready : InboxState.signedOut;
  @override
  String? get error => null;
  @override
  String? get account => ready ? '@me' : null;
  @override
  List<InboxChat> get chats => [
        InboxChat(network: id, id: 'g1', title: 'Weekend crew', date: DateTime(2026, 12, 9, 12), snippet: 'tent is packed', unread: 2, group: true),
        InboxChat(network: id, id: 'c2', title: 'Jo', date: DateTime(2026, 12, 8, 12)),
      ];
  @override
  List<InboxMessage> messagesOf(String chatId) => [
        InboxMessage(
          id: 'm1',
          text: 'Who has the tent?',
          date: DateTime(2026, 12, 9, 11),
          mine: false,
          sender: 'Jo',
          media: const [InboxMedia(kind: 'photo', fileId: 5, name: 'tent.jpg')],
          reactions: const [InboxReaction(emoji: '👍', count: 2, mine: true)],
          replyTo: 'm0',
        ),
      ];
  @override
  Future<void> load(String chatId, {bool older = false}) async => done.add('load $chatId');
  @override
  Future<void> send(String chatId, String text) async => done.add('send $chatId $text');
  @override
  Future<void> reply(String chatId, String messageId, String text) async => done.add('reply $chatId $messageId $text');
  @override
  Future<void> react(String chatId, String messageId, String emoji, {bool remove = false}) async => done.add('react $chatId $messageId $emoji $remove');
  @override
  Future<void> markRead(String chatId) async => done.add('read $chatId');
  @override
  Future<GroupDetails?> groupDetails(String chatId) async => chatId != 'g1'
      ? null
      : const GroupDetails(
          title: 'Weekend crew',
          supports: {GroupFeature.title},
          people: [GroupPerson(id: '1', name: 'Jo', admin: true, owner: true), GroupPerson(id: '3', name: 'Me', number: '15550001111', me: true)],
          canEditInfo: true,
          canAddPeople: true,
        );
  @override
  Future<GroupDetails?> changeGroup(String chatId, GroupChange change) async {
    changes.add(change);
    return null;
  }

  @override
  set watching(String? chatId) {}
  @override
  Future<void> start(AppState app) async {}
  @override
  Future<void> signOut() async {}
}
