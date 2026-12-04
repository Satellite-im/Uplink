import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghost_messaging/emoticons.dart';

// Faces typed as letters become emoji (GMFB-128, tintin: "convert :D :P :O, etc. to emojis when typed"): as the space
// after one is typed, and the last one as the message goes. lib/emoticons.dart.
void main() {
  TextEditingValue at(String text, [int? cursor]) => TextEditingValue(text: text, selection: TextSelection.collapsed(offset: cursor ?? text.length));

  // [before] with [typed] typed at its end, as the box would hand it over, and what it becomes (null: left alone).
  String? typing(String before, String typed) => Emoticons.expand(at(before), at(before + typed))?.text;

  test('a face becomes its emoji as the space after it is typed, the cursor after the space', () {
    expect(typing('lol :D', ' '), 'lol 😃 ');
    expect(typing(':P', ' '), '😛 ');
    expect(typing('love you <3', '\n'), 'love you ❤️\n');
    expect(typing('hm :/', ' '), 'hm 😕 ');
    final out = Emoticons.expand(at('ok :)'), at('ok :) '))!;
    expect(out.selection.baseOffset, out.text.length);
  });

  test('only a face standing alone', () {
    expect(typing('see http://', ' '), isNull);
    expect(typing('at 10:30', ' '), isNull);
    expect(typing('a:D', ' '), isNull);
    expect(typing(':Dog', ' '), isNull);
    expect(typing('option B)', ' '), isNull);
    expect(typing('drive D:', ' '), isNull);
    expect(typing('plain words', ' '), isNull);
  });

  test('not inside code, and not words put in whole', () {
    expect(typing('run `x :D', ' '), isNull);
    expect(typing('run `x` :D', ' '), 'run `x` 😃 ');
    // A paste of "hi :D " at once is left as written.
    expect(Emoticons.expand(at(''), at('hi :D ')), isNull);
    // A space typed in the middle of the words, before a face, changes nothing after it.
    expect(Emoticons.expand(at(':Dx', 2), at(': Dx', 2)), isNull);
  });

  test('the face a message ends with becomes its emoji as it goes', () {
    expect(Emoticons.finished('see you :D'), 'see you 😃');
    expect(Emoticons.finished('see you :D  '), 'see you 😃  ');
    expect(Emoticons.finished(':O'), '😮');
    expect(Emoticons.finished('ends at 10:30'), 'ends at 10:30');
    expect(Emoticons.finished('`:D'), '`:D');
  });
}
