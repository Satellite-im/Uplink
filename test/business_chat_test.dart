import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/plugins/plugin.dart';
import 'package:ghost_messaging/sms.dart';

/// A business that writes by RCS (a carrier's notices, a shop's receipts) has an id where a person has a number, and
/// its conversation was called by that id, or by the code the phone's database keeps it under. The phone now says what
/// Google Messages calls it (android RcsBusiness, Store.contact: `business`), and the screens call it that.
///
/// The id is made up; the stand-in is its base32 as any encoder gives it.
void main() {
  const standIn = 'mfrw2zk7mjqw4227gr4do2zsnu4xcx3bm5sw45caojrg2lthn5xwo@bot.rcs.google.com';

  Conversation chat(Map<String, Object?> person) => Conversation.from({
        'id': 7,
        'date': 900,
        'people': [person],
        'snippet': 'Your statement is ready',
        'heard': 'Your statement is ready',
        'unread': true,
      });

  test('a business chat is called by the business\'s name, not by its id', () {
    final c = chat({'address': standIn, 'name': null, 'photo': null, 'business': 'Acme Bank'});
    expect(c.title, 'Acme Bank');
    expect(c.people.single.label, 'Acme Bank', reason: 'what the conversation\'s own header says');
    expect(c.people.single.address, standIn, reason: 'what it is written to by is as it was');
    expect(c.group, isFalse);
  });

  test('a person goes by their own name, and a number nobody knows by the number', () {
    expect(chat({'address': '+15551230001', 'name': 'Maya Chen', 'photo': null}).title, 'Maya Chen');
    expect(chat({'address': '+15551230001', 'name': null, 'photo': null}).title, '+15551230001');
    // A phone from before this says nothing of a business: the address, as it was.
    expect(chat({'address': standIn, 'name': null, 'photo': null}).title, standIn);
    expect(chat({'address': standIn, 'name': null, 'business': ''}).title, standIn);
  });

  test('a name in the contacts stands before what Google Messages calls them', () {
    expect(chat({'address': '+15551230001', 'name': 'Maya Chen', 'business': 'Someone Else'}).title, 'Maya Chen');
  });

  test('a business is in nobody\'s contacts: what is sorted for someone unknown is for it too', () {
    final facts = MessageFacts.conversation(chat({'address': standIn, 'name': null, 'photo': null, 'business': 'Acme Bank'}));
    expect(facts.contact, isFalse);
    expect(facts.senders, [standIn]);
    expect(facts.text, 'Your statement is ready');
    expect(facts.outgoing, isFalse, reason: 'the words are theirs');
    expect(MessageFacts.conversation(chat({'address': '+15551230001', 'name': 'Maya Chen'})).contact, isTrue);
  });
}
