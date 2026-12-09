/// Words handed to a conversation's composer before it is open (Matt, 2026-12-09, TL;DR's suggested replies): a reply
/// pressed on a TL;DR card opens its conversation with the words written in, to send or change, as a reply chip over
/// the composer does. The composer takes them as it starts, once; nothing is sent by itself.
///
/// Keyed as TL;DR's cards are (lib/tldr.dart): `text:<thread>` for texts and friends, `net:<network>:<chat>` for
/// another network's chat, `space:<seed>` for a space.
abstract final class ComposerHandoff {
  static final Map<String, String> _waiting = {};

  /// [words] wait for [key]'s composer, in place of any that waited before.
  static void put(String key, String words) => _waiting[key] = words;

  /// The words waiting for [key]'s composer, taken; null where none wait.
  static String? take(String key) => _waiting.remove(key);
}
