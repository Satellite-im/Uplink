import 'package:ghost_relay/federation.dart';
import 'package:ghost_relay/settings_file.dart';
import 'package:test/test.dart';

/// The relay's settings file (lib/settings_file.dart; Matt, 2026-12-06: "a binary ... which generates a config file
/// with standard values that will connect it to our network").
void main() {
  test('a NAME=value file is read as the example writes it: comments, blanks, quotes and bad names passed over', () {
    expect(parseSettings('# a note\n\nPORT=9000\nGHOST_FED = list \nQUOTED="a b"\nSINGLE=\'x\'\n1BAD=no\nnoequals\n=empty\n'), {'PORT': '9000', 'GHOST_FED': 'list', 'QUOTED': 'a b', 'SINGLE': 'x'});
  });

  test('the environment is taken over the file', () {
    expect(mergedSettings({'PORT': '9000', 'GHOST_FED': 'list'}, {'PORT': '7000'}), {'PORT': '7000', 'GHOST_FED': 'list'});
  });

  test('a public address is a hub\'s, however it is typed', () {
    expect(publicHubFrom('relay.example.com'), 'wss://relay.example.com/hub');
    expect(publicHubFrom('https://Relay.Example.com/'), 'wss://relay.example.com/hub');
    expect(publicHubFrom('wss://relay.example.com:8443/hub'), 'wss://relay.example.com:8443/hub');
    expect(publicHubFrom('ws://10.0.0.5:8787'), 'ws://10.0.0.5:8787/hub');
    expect(publicHubFrom(''), isNull);
    expect(publicHubFrom('not a host'), isNull);
  });

  test('the standard settings link with Uplink\'s official relays and no other, kept linked to the box, held on disk', () {
    final s = parseSettings(standardSettings(publicHub: 'wss://relay.example.com/hub', port: 9000));
    expect(s['PORT'], '9000');
    expect(s['GHOST_PUBLIC_HUB'], 'wss://relay.example.com/hub');
    expect(s['GHOST_HUB_KEEP_HELD'], '1');
    final fed = FedConfig.fromEnvironment(s);
    expect(fed.problems, isEmpty);
    expect(fed.mode, FedMode.list);
    expect(fed.allow, containsAll(['deepspaceshipping.co', 'sea.deepspaceshipping.co', 'syd.deepspaceshipping.co', 'satellite.im']));
    expect(fed.keep, ['wss://deepspaceshipping.co/hub']);
    expect(fed.publicHub, 'wss://relay.example.com/hub');
    // Without an address it still reads cleanly, saying how to set one.
    final bare = standardSettings();
    expect(parseSettings(bare).containsKey('GHOST_PUBLIC_HUB'), isFalse);
    expect(bare, contains('# GHOST_PUBLIC_HUB=wss://relay.example.com/hub'));
  });

  test('a service set up by hand isn\'t written a file at its first start', () {
    expect(environmentSaysAnything({'HOME': '/root', 'PATH': '/bin'}), isFalse);
    expect(environmentSaysAnything({'GHOST_FED': 'off'}), isTrue);
    expect(environmentSaysAnything({'PORT': '8787'}), isTrue);
  });

  test('--config names the file, else relay.env where the relay started', () {
    expect(settingsFileFor(['--config', '/etc/uplink/relay.env']).path, '/etc/uplink/relay.env');
    expect(settingsFileFor(['--port', '8787']).path, 'relay.env');
  });
}
