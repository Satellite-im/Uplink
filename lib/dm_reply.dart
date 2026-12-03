/// Replies in a conversation with a person or a group of friends (GMFB-93, @tintin, Windows 0.13.7: "When you right
/// click the message you can't reply to users message in DM like you can in servers/circles"). A conversation's
/// messages are words alone, a text or a friend's message alike, so the reply is written into them the way people
/// have long quoted in a text: the start of the message answered on a first line led by "> ", the answer under it.
/// Any phone shows that as a quote and an answer; Uplink draws the first line as a quote at the bubble's head.
library;

/// How much of the message answered is quoted: its first line, cut to this many characters.
const dmReplyMost = 80;

/// The quote's lead.
const _lead = '> ';

/// A message that answers another: the start of the one answered, and the answer.
typedef DmReply = ({String quote, String text});

/// What is sent for [answer] to a message whose words are [answered]: its first line, cut to [dmReplyMost], led by
/// "> ", then the answer. Where nothing of [answered] is words (a picture alone), "A picture or a file" is quoted.
String dmReplyBody(String answered, String answer) {
  final quote = dmReplyQuote(answered);
  return '$_lead$quote\n$answer';
}

/// The start of [words] as a reply quotes it: its first line that is not itself a quote, without a lead of its own,
/// cut to [dmReplyMost].
String dmReplyQuote(String words) {
  // A reply quoted again quotes the answer, not the quote over it.
  final own = dmReplyOf(words)?.text ?? words;
  final line = own.trim().split('\n').first.trim();
  if (line.isEmpty) return 'A picture or a file';
  return line.length > dmReplyMost ? '${line.substring(0, dmReplyMost - 1)}…' : line;
}

/// [body] as a reply: a first line led by "> " with words in it, and an answer under it. Null for any other message,
/// one that is only a quote among them.
DmReply? dmReplyOf(String body) {
  if (!body.startsWith(_lead)) return null;
  final end = body.indexOf('\n');
  if (end < 0) return null;
  final quote = body.substring(_lead.length, end).trim();
  final text = body.substring(end + 1).trim();
  if (quote.isEmpty || text.isEmpty) return null;
  return (quote: quote, text: text);
}

/// [body] as a line that stands for it (the conversation's line in the list, a notification): a reply by its answer,
/// anything else as it is.
String dmReplyShown(String body) => dmReplyOf(body)?.text ?? body;
