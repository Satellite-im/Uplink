// Matt, 2026-12-07: "often times when i chat on mobile and then switch to desktop a bunch of the messages are missing
// and the sidebar of chats don't match up 1 to 1".
//
// A computer paired with a phone (not signed in to the account itself) was a device of nobody's account: it had no
// number on the account's list, so it never asked its phone for what it had missed, and the phone, which answers only
// the devices on that list, would not have answered it. And where two devices of an account asked at once, the app
// asked the relay about both at once and took the first answer for each.
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/account/account.dart';
import 'package:ghost_messaging/friends/own_devices.dart';
import 'package:ghost_messaging/net/carrier.dart';
import 'package:ghost_messaging/net/crypto.dart';
import 'package:ghost_messaging/net/hub_carrier.dart';
import 'package:ghost_relay/accounts.dart';
import 'package:ghost_relay/handles.dart';
import 'package:ghost_relay/hub.dart';

import 'support/hub_pair.dart';

void main() {
  /// The relay's list: who it would vouch for, by the account's address, the device's number and its name on the hub.
  final onList = <(String, String, String), String>{};
  final askedOf = <String>[];

  setUp(() {
    onList.clear();
    askedOf.clear();
  });

  OwnDevices devices({String? address, bool holdsKey = false, Set<String> linked = const {}, String? phoneAddress, bool relayDown = false}) => OwnDevices(
        address: () => address,
        device: () => 'device-here',
        name: () => 'This one',
        holdsKey: () => holdsKey,
        linked: () => linked,
        phoneAddress: () => phoneAddress,
        listed: (account, device, hub) async {
          askedOf.add(account);
          if (relayDown) throw StateError('the relay can\'t be reached');
          return onList[(account, device, hub)];
        },
      );

  group('this device is one of an account\'s', () {
    test('where it is signed in to it', () {
      expect(devices(address: 'acct-matt', holdsKey: true).here, (device: 'device-here', name: 'This one'));
    });

    test('where it is a computer its phone handed the account\'s key: it signs in to nothing', () {
      expect(devices(holdsKey: true).here, (device: 'device-here', name: 'This one'));
    });

    test('and not where it is in no account and holds no key of one', () {
      expect(devices().here, isNull);
      expect(devices(phoneAddress: 'acct-matt').here, isNull, reason: 'paired, and not handed the key yet: it could open nothing it was sent');
    });
  });

  group('another device is vouched for', () {
    test('where the relay has it on the account\'s list under the name the hub says sent the asking', () async {
      onList[('acct-matt', 'device-mac', 'hub-mac')] = 'Matt\'s Mac';
      final phone = devices(address: 'acct-matt', holdsKey: true);
      expect(await phone.vouch('device-mac', 'hub-mac'), 'Matt\'s Mac');
      expect(await phone.vouch('device-mac', 'hub-thief'), isNull, reason: 'someone holding the key who names a listed device');
      expect(await phone.vouch('device-gone', 'hub-mac'), isNull);
      expect(await phone.vouch('', 'hub-mac'), isNull);
      expect(await phone.vouch('device-mac', ''), isNull, reason: 'the hub vouched for nobody');
    });

    test('by a phone, where it is a computer paired with it: by the name on the hub the computer said over the pairing', () async {
      final phone = devices(address: 'acct-matt', holdsKey: true, linked: {'hub-paired-mac'});
      expect(await phone.vouch('device-of-the-mac', 'hub-paired-mac'), '', reason: 'on no list: it has no name there');
      expect(await phone.vouch('device-of-the-mac', 'hub-unpaired'), isNull);
      // A phone in no account at all still answers its own computer.
      expect(await devices(holdsKey: true, linked: {'hub-paired-mac'}).vouch('device-of-the-mac', 'hub-paired-mac'), '');
      expect(askedOf, ['acct-matt', 'acct-matt'], reason: 'the list is asked first; with no account there is none to ask');
    });

    test('by a paired computer, where it is on its phone\'s account\'s list: the phone itself, and the account\'s other devices', () async {
      onList[('acct-matt', 'device-phone', 'hub-phone')] = 'Matt\'s phone';
      final mac = devices(holdsKey: true, phoneAddress: 'acct-matt');
      expect(await mac.vouch('device-phone', 'hub-phone'), 'Matt\'s phone');
      expect(await mac.vouch('device-phone', 'hub-thief'), isNull);
      expect(askedOf, ['acct-matt', 'acct-matt']);
      // Its phone in no account (or not said yet): nobody to ask about, nobody vouched for.
      expect(await devices(holdsKey: true).vouch('device-phone', 'hub-phone'), isNull);
    });

    test('by the pairing alone while the relay can\'t say', () async {
      onList[('acct-matt', 'device-mac', 'hub-mac')] = 'Matt\'s Mac';
      final phone = devices(address: 'acct-matt', holdsKey: true, linked: {'hub-paired-mac'}, relayDown: true);
      expect(await phone.vouch('device-mac', 'hub-mac'), isNull, reason: 'never on the device\'s own word');
      expect(await phone.vouch('device-of-the-mac', 'hub-paired-mac'), '');
    });
  });

  group('the relay asked about two devices at once', () {
    test('says of each what is so of it: one answer is never taken for both', () async {
      final handles = Handles();
      final memory = MemoryHub(Hub(handles: handles, accounts: Accounts(handles: handles)));
      final hub = HubCarrier(url: memory.url, signer: KeysSigner(NetKeys.generate()), dial: memory.dial);
      addTearDown(hub.stop);
      await hub.start();
      for (var i = 0; i < 200 && hub.state.value != CarrierState.up; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(hub.state.value, CarrierState.up);
      final relay = HubAccountRelay(hub: () => hub);
      // An answer says which account it is of (`a`) and not which device: asked of two at once, both askings used to
      // take whichever answer came first.
      final answers = await Future.wait([
        for (final a in ['account-one', 'account-two', 'account-three']) relay.ask({'dir': 'acct-hello', 'a': a, 'd': 'device-of-$a', 'h': 'hub-of-$a'}),
      ]);
      expect([for (final m in answers) m['a']], ['account-one', 'account-two', 'account-three']);
      // One that fails holds none of those behind it.
      final later = await Future.wait<Object?>([
        relay.ask({'dir': 'acct-hello'}).then<Object?>((m) => m, onError: (Object e) => e),
        relay.ask({'dir': 'acct-hello', 'a': 'account-four', 'd': 'd', 'h': 'h'}),
      ]);
      expect((later.last as Map)['a'], 'account-four');
    });
  });
}
