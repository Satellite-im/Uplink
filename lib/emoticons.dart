import 'package:flutter/services.dart' show TextEditingValue, TextRange, TextSelection;

/// Faces typed as letters become emoji (GMFB-128, tintin, Windows 0.13.7: "instead of using only emojis tab convert
/// :D :P :O, etc. to emojis when typed"; Matt: on by default, a switch in Settings › Messages): ":D" is 😃 once the
/// space after it is typed, or as the message goes ([Emoticons.finished]).
///
/// Only a face standing alone: at the start or after a space, and followed by one. "http://", "10:30", "a:D" and
/// ":Dog" stay as they are, and nothing changes inside `code`. Words put in whole (a draft, a paste, a message being
/// edited) are left as written until they are sent.
class Emoticons {
  Emoticons._();

  /// The setting's key (AppState.flag): on unless switched off.
  static const key = 'emoticons';

  /// Each face and its emoji.
  static const Map<String, String> faces = {
    ':)': '🙂', ':-)': '🙂', '(:': '🙂',
    ':D': '😃', ':-D': '😃', 'xD': '😆', 'XD': '😆',
    ';)': '😉', ';-)': '😉',
    ':P': '😛', ':p': '😛', ':-P': '😛', ':-p': '😛', ';P': '😜', ';p': '😜',
    ':O': '😮', ':o': '😮', ':-O': '😮', ':-o': '😮',
    ':(': '🙁', ':-(': '🙁', ":'(": '😢', '>:(': '😠',
    ':|': '😐', ':-|': '😐', ':/': '😕', ':-/': '😕',
    ':*': '😘', ':-*': '😘', 'B-)': '😎', ':S': '😖',
    '<3': '❤️', '</3': '💔', 'o/': '👋', '\\o/': '🙌',
  };

  static bool _space(int c) => c == 0x20 || c == 0x0A || c == 0x09;

  /// Whether [at] in [text] is inside `code`: an odd number of backticks before it.
  static bool _inCode(String text, int at) => '`'.allMatches(text.substring(0, at)).length.isOdd;

  /// The face ending at [end] in [text], standing alone from what is before it: its start and its emoji, or null.
  static (int, String)? _faceEndingAt(String text, int end) {
    var start = end;
    while (start > 0 && !_space(text.codeUnitAt(start - 1))) {
      start--;
    }
    final emoji = faces[text.substring(start, end)];
    if (emoji == null || _inCode(text, start)) return null;
    return (start, emoji);
  }

  /// [now] with the face before the space just typed made its emoji, where the change from [was] typed that one space
  /// or line at the cursor; null otherwise. "lol :D " becomes "lol 😃 ", the cursor after the space.
  static TextEditingValue? expand(TextEditingValue was, TextEditingValue now) {
    final s = now.selection;
    if (!s.isValid || !s.isCollapsed || now.text.length != was.text.length + 1) return null;
    final text = now.text, cursor = s.baseOffset;
    if (cursor < 2 || cursor > text.length || !_space(text.codeUnitAt(cursor - 1))) return null;
    // The space is what was typed: the words before and after it are what they were.
    if (was.text != text.substring(0, cursor - 1) + text.substring(cursor)) return null;
    final face = _faceEndingAt(text, cursor - 1);
    if (face == null) return null;
    final (start, emoji) = face;
    final out = text.replaceRange(start, cursor - 1, emoji);
    final at = start + emoji.length + 1;
    return TextEditingValue(text: out, selection: TextSelection.collapsed(offset: at), composing: TextRange.empty);
  }

  /// [text] as it goes, its last face made its emoji where it ends with one: "see you :D" is "see you 😃". The faces
  /// before were made so as the space after each was typed.
  static String finished(String text) {
    final trimmed = text.trimRight();
    final face = _faceEndingAt(trimmed, trimmed.length);
    if (face == null) return text;
    final (start, emoji) = face;
    return trimmed.replaceRange(start, trimmed.length, emoji) + text.substring(trimmed.length);
  }
}
