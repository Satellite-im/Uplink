// Which official relay a relay on another device is asked through, by what was typed to pair with it (Matt,
// 2026-12-06: its name and code alone said "It can't be reached just now"): the one its link names, else the one
// relays dial unless told another.

import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/relay_host/hub_manage_link.dart';

void main() {
  const relay = '969fa76a9b0401793a7cae03452d3408';

  test('a link names its official relay', () {
    expect(pairingVia('ghostmsg://relay-pair?r=$relay&c=WE3EV21HFGY5&v=${Uri.encodeQueryComponent('wss://ewr.deepspaceshipping.co/hub')}'), 'wss://ewr.deepspaceshipping.co/hub');
  });

  test('a name and code typed go to the one relays dial unless told another', () {
    expect(pairingVia('$relay WE3E-V21H-FGY5'), relayDefaultVia);
    expect(pairingVia('ghostmsg://relay-pair?r=$relay&c=WE3EV21HFGY5'), relayDefaultVia);
  });

  test('a code alone, or nothing, names none', () {
    expect(pairingVia('WE3E-V21H-FGY5'), isNull);
    expect(pairingVia(''), isNull);
  });
}
