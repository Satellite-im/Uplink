/// The pack format "ghost-plugin/1" is in the uplink_plugin_kit package (packages/uplink_plugin_kit,
/// UplinkMessenger/uplink-plugin-kit) since 2026-12-10: its limits, vocabularies, ids and checks. What stays here is
/// the app's side of it: whether this is an App Store build, where the app is, what a pack is shown and may act on (the
/// app's messages and its sign-in codes), and the lines its page draws.
library;

import 'package:uplink_plugin_kit/format.dart';

import '../../art/lucide.g.dart';
import '../../platform_info.dart';
import '../../sms.dart';
import '../../store_build.dart' show appStoreBuild;
import '../codes.dart' show signInCode;
import '../plugin.dart';
import 'manifest.dart';

export 'package:uplink_plugin_kit/format.dart';

/// An App Store build (`--dart-define=GHOST_STORE=appstore`, lib/store_build.dart): no plugins in development and no API to load them, since a
/// storefront of other developers' features reads against the App Store's rules however its packs are made.
const bool packAppStoreBuild = appStoreBuild;

/// 'phone', 'computer' or 'iPhone': where this app is, as the Plugins page says it (lib/ui/plugins_page pluginsHere).
String packHere() => Sms.remote ? (PlatformInfo.isIOS ? 'iPhone' : 'computer') : 'phone';

/// Whether a pack is shown [f] at all. A pack reads texts from a number not in the phone's contacts, one to one, and
/// nothing else: a stranger's rules never see a contact's words, the person's own, a group's (whose last words may be
/// anyone's, and whose sender who matches nobody reads as not a contact), a text sent with Uplink's own
/// encryption, another network's chat, or a circle's or a space's message.
bool packSees(MessageFacts f) =>
    !f.contact &&                                   // never anyone in the phone's contacts
    (!f.contactByName || MessageFacts.contactsReadable) && // and only where "not a contact" can be told: without Contacts no number has a name, so everyone would read as a stranger (review, 2026-11-20)
    f.outgoing == false &&                          // words known to be theirs: never the person's own, nor a list row whose words may be either
    !f.group &&                                     // never a group: its last words may be anyone's, and a sender who matches nobody reads as not a contact
    !f.encrypted &&                                 // never a text sent with Uplink's own encryption
    f.thread >= 0 &&                                // a texts conversation: other networks' chats are ListPlugins.chatThread (below -2^40), inbox and space messages -1, bridged ones below -1
    (f.network == null || f.network == 'sms') &&    // texts only
    f.senders.length == 1 &&
    !f.senders.single.startsWith('@');              // not a friend by username (UsernameChats.addressOf is '@<name>')

/// What a pack may do to a conversation it sees: sort it, keep it filed, draw its row, mark it read or take its
/// notification away. Never for a text with a sign-in code in it (lib/plugins/codes.dart signInCode, Notifier.otp's
/// rules, and the wider [packMayHoldCode]), whatever Codes' own switch says: a pack can tag a bank's code, never hide
/// it. Nor while such a text waits unread under newer words ([MessageFacts.codeWaiting]): marking the conversation read
/// or taking its one notification away would hide that code just the same (review, 2026-11-20).
bool packMayAct(MessageFacts f) => packSees(f) && !f.codeWaiting && signInCode(f.text) == null && !packMayHoldCode(f.text);

// --- what a pack's page says it does -----------------------------------------------------------------------------------

/// A.11's lines for [pack], on [here] (default packHere()); a pack has its permissions, its links and its rules, so the
/// lines are always made from the file itself, never from a listing's words. Each line is there where the pack's
/// rules do what it says; on a computer or an iPhone, where a pack's incoming rules never run, it says only what runs
/// there.
List<PluginReach> packReaches(PluginPack pack, {String? here}) {
  final at = here ?? packHere();
  final phone = at == 'phone';
  final verbs = {for (final a in pack.rules.actions) a.verb};
  final asks = {for (final r in pack.rules.incoming) ...r.verbs};
  final host = pack.links.isEmpty ? null : Uri.tryParse(pack.links.first)?.host;
  return [
    // Without Contacts no number has a name, and a stranger can't be told from a contact: it then reads nothing.
    PluginReach(Lucide.eye, 'Reads texts from numbers not in your contacts', 'Their words and who they\'re from, on this $at, to sort them. Never your contacts\' texts, group texts, texts sent with Uplink\'s encryption, your own, chats on other networks, or circles and spaces. Nothing at all while Uplink can\'t read your contacts.'),
    if (pack.rules.sections.isNotEmpty) const PluginReach(Lucide.listFilter, 'Sorts texts into its own tabs and kinds', 'They leave Messages for its tab while it\'s added. Remove it and they\'re back. Texts with a sign-in code in them are never sorted.'),
    if (verbs.contains('move')) const PluginReach(Lucide.folderInput, 'Moves a conversation when you ask', 'Only when you press its button, into its own tabs or back to Messages.'),
    if (phone && (verbs.contains('markread') || asks.contains('markread')))
      const PluginReach(Lucide.checkCheck, 'Can mark texts as read', 'Only the conversation you press it on, or texts in its own tabs and kinds as they come once you switch that on in its settings. A text marked read loses its notification.')
    else if (verbs.contains('markread'))
      const PluginReach(Lucide.checkCheck, 'Can mark texts as read', 'Only the conversation you press it on.'),
    if (phone && asks.contains('mute')) const PluginReach(Lucide.bell, 'Can silence notifications', 'Only texts in its own tabs and kinds, once you switch that on in its settings. Each one\'s notification is taken away as it comes.'),
    if (verbs.contains('copy')) const PluginReach(Lucide.copy, 'Copies to your clipboard when you ask', 'Only when you press its button.'),
    if (verbs.contains('write')) const PluginReach(Lucide.pencil, 'Writes a reply for you to send', 'Only when you press its button. Nothing is sent until you send it.'),
    if (verbs.contains('link')) PluginReach(Lucide.link, 'Opens ${host ?? 'a page'} in your browser', 'Only when you press its button. The address never changes, and nothing from your texts goes with it.'),
    const PluginReach(Lucide.shieldCheck, 'Can\'t reach the internet', 'It has no way to send anything over the internet itself. A button you press can open its page in your browser or copy words to your clipboard.'),
  ];
}

/// The page's "What it adds" lines for [pack], on [here] (default packHere()): its tabs, then its kinds, then the
/// places its buttons go, then what it does as texts come (on a phone; elsewhere one line says it doesn't run there),
/// then its settings.
List<String> packAdds(PluginPack pack, {String? here}) {
  final at = here ?? packHere();
  final sections = pack.rules.sections;
  final slots = {for (final a in pack.rules.actions) ...a.slots};
  String labelOf(String key) => sections.where((s) => s.key == key).firstOrNull?.label ?? key;
  final asks = <String>[
    if (at == 'phone')
      for (final r in pack.rules.incoming)
        for (final verb in r.verbs) verb == 'markread' ? 'Can mark ${labelOf(r.section)} texts as read as they come, once you switch it on' : 'Can silence ${labelOf(r.section)} texts as they come, once you switch it on',
    if (at != 'phone' && pack.rules.incoming.isNotEmpty) 'On your phone it can also mark read or silence texts as they come; not on this $at.',
  ];
  return [
    for (final s in sections)
      if (s.kind == 'tab') 'A ${s.label} tab in the list',
    for (final s in sections)
      if (s.kind == 'filter') 'A kind in the list\'s filter: ${s.label}',
    if (slots.contains('list.conversation.menu')) 'Choices in a conversation\'s menu in the list',
    if (slots.contains('conversation.header')) 'A button in a conversation\'s header',
    if (slots.contains('conversation.message.menu')) 'Choices in a message\'s menu',
    ...asks,
    if (pack.settings.isNotEmpty) 'Settings of its own, on its page',
  ];
}
