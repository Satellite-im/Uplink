/// The command palette: one field, on Cmd+K (KeyCommand.quickSwitch, whose keys Settings changes), that goes anywhere
/// in the app and runs what the app can do (Matt, 2026-12-11: "I think adding the command pallete is good either
/// way"). It grew from the quick switcher (GMFB-41), which listed the newest conversations and the app's places.
///
/// Nothing here is a feature of its own: every row is something a page, a row or a key of the app already does, and
/// runs the same code. What it lists, in the order it is offered:
///
/// - **With nothing typed**: the newest conversations ("Recent"), then what can be done ("Do"), then the app's places
///   ("Go to").
/// - **With something typed**: "People and circles" (every conversation by its name, its people and their numbers;
///   the circles and their spaces; spaces of one's own; and friends and contacts with no conversation yet), "Do", "Go
///   to" (the places and Settings' pages by name), and "In messages" (conversations whose newest message or draft
///   says it: the same words the list's own search field looks through, which is all the app searches of messages).
///
/// The kit's palette (packages/glacier) filters, ranks and draws: within a group a name that starts with what was
/// typed is before one that only holds it, and both are before a hit on a number or another keyword. Each group is a
/// band of its own, so the groups stay whole and in this order. The rows are narrowed here first, by their words and
/// keywords alone: the kit also matches a row's heading, which would bring every conversation up for "an" under
/// "People and circles".
///
/// The list is made only while the palette is up, and again at each letter: a look through the conversations held
/// (strings made once for each, [_hay]), never a read of the phone. The phone's contacts are the one thing asked for,
/// a moment after the typing stops, and are added when they come.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../app_state.dart';
import '../art/app_icon.dart';
import '../art/ghost_icons.dart';
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../circles/circles.dart';
import '../friends/buddies.dart';
import '../inbox/people.dart' show numberKey;
import '../keys.dart';
import '../kit/fold.dart';
import '../l10n/words.dart';
import '../net/tunnel/tunnel.dart';
import '../sms.dart';
import '../store_build.dart';
import '../voice/channels.dart';
import '../vpn/vpn.dart';
import 'common.dart';
import 'conversations.dart';
import 'feedback_screen.dart' show FeedbackButton;
import 'hide_from_relay.dart' show chooseTunnel, tunnelSays;
import 'settings.dart';
import 'settings_panes.dart' show settingsSections;
import 'shell.dart';
import 'thread.dart' show callFriend, callableFriend;
import 'tor_chip.dart' show TorChip;

/// One row of the palette: what the kit lists ([command]), the icon at its start, and what choosing it does.
@immutable
class PaletteRow {
  const PaletteRow(this.command, this.run, {this.icon});
  final CommandDescriptor command;
  final VoidCallback run;
  final LucideIcon? icon;

  String get id => command.id;
}

/// What Settings › Keyboard shortcuts calls each command the palette has a row for (lib/keys.dart), in the language
/// drawn. Each is written out here because the words file is made from words written in the code (tool/l10n.dart),
/// which the commands' own names, handed on by name, are not; so a row here and the same command's row in Settings
/// are both translated by it. test/command_palette_test.dart holds the two to the same English.
String keyCommandLabel(KeyCommand c) => switch (c) {
      KeyCommand.quickSwitch => 'Command palette'.t,
      KeyCommand.search => 'Search'.t,
      KeyCommand.closePage => 'Close the page'.t,
      KeyCommand.toggleSidebar => 'Show or hide the list'.t,
      KeyCommand.back => 'Back'.t,
      KeyCommand.forward => 'Forward'.t,
      KeyCommand.nextChat => 'Next conversation'.t,
      KeyCommand.previousChat => 'Previous conversation'.t,
      KeyCommand.toggleMute => 'Mute or unmute'.t,
      KeyCommand.toggleDeafen => 'Deafen or undeafen'.t,
      KeyCommand.leaveCall => 'Leave the call'.t,
      KeyCommand.miniWindow => 'Mini window'.t,
      _ => c.label.t,
    };

class CommandPalette extends StatefulWidget {
  const CommandPalette({super.key, required this.shell, required this.open, required this.onOpenChange});

  /// The app's frame: where everything chosen is opened, and what says which conversation is open.
  final AppShellState shell;
  final bool open;
  final ValueChanged<bool> onOpenChange;

  /// How many of the newest conversations are listed with nothing typed.
  static const recentMost = 7;

  /// The most rows of people, circles and spaces a search lists: more than anyone reads down, with the names that
  /// start with what was typed kept first.
  static const peopleMost = 60;

  /// The most hits in messages a search lists, and the fewest letters it looks for.
  static const messagesMost = 5;
  static const messagesFrom = 2;

  /// The most of the phone's contacts a search adds.
  static const contactsMost = 8;

  /// The palette on the screen, for a test to read its rows.
  @visibleForTesting
  static CommandPaletteState? live;

  @override
  State<CommandPalette> createState() => CommandPaletteState();
}

class CommandPaletteState extends State<CommandPalette> {
  /// What is typed, trimmed.
  String _query = '';

  /// The phone's contacts that answer [_contactsFor], as the phone gave them; asked a moment after the typing stops.
  List<Map<String, String?>> _contacts = const [];
  String _contactsFor = '';
  Timer? _debounce;

  /// Counts the contact searches begun, so an answer that comes after a newer one was asked is dropped.
  int _asked = 0;

  /// The rows as last listed, by id: what [_run] runs.
  Map<String, PaletteRow> _rows = const {};

  /// Settings' pages, read once each time the palette opens.
  List<PaletteRow>? _pages;

  AppShellState get _shell => widget.shell;
  Tunnel get _tunnel => Tunnel.instance;
  Vpn get _vpn => Vpn.instance;

  /// A conversation's name, its people and their addresses, lower-cased once for as long as it is held: what a search
  /// of thousands looks through at each letter.
  static final Expando<String> _hay = Expando();

  @override
  void initState() {
    super.initState();
    CommandPalette.live = this;
  }

  @override
  void didUpdateWidget(CommandPalette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) return;
    // Opened or put away: nothing typed, nothing asked of the phone, and Settings' pages read afresh next time.
    _debounce?.cancel();
    _asked++;
    _query = '';
    _contacts = const [];
    _contactsFor = '';
    _pages = null;
    if (!widget.open) _rows = const {};
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (identical(CommandPalette.live, this)) CommandPalette.live = null;
    super.dispose();
  }

  // --- what is typed ---------------------------------------------------------------------------------------------------

  void _typed(String typed) {
    final q = typed.trim();
    if (q == _query) return;
    setState(() => _query = q);
    _debounce?.cancel();
    if (q.length < CommandPalette.messagesFrom) {
      _asked++;
      if (_contacts.isNotEmpty) setState(() => _contacts = const []);
      return;
    }
    // The phone's contacts, once the typing has stopped for a moment (as the Contacts page asks, lib/ui/contacts.dart):
    // typing never waits for them.
    _debounce = Timer(const Duration(milliseconds: 150), () => unawaited(_lookContacts(q)));
  }

  Future<void> _lookContacts(String q) async {
    final asked = ++_asked;
    List<Map<String, String?>> found;
    try {
      found = await Sms.instance.searchContacts(q);
    } catch (_) {
      found = const [];
    }
    if (!mounted || asked != _asked || !widget.open) return;
    setState(() {
      _contacts = found;
      _contactsFor = q;
    });
  }

  // --- the rows --------------------------------------------------------------------------------------------------------

  /// The palette's rows as they stand, for a test: none while it is put away.
  @visibleForTesting
  List<PaletteRow> get rows => widget.open ? _list() : const [];

  /// Chooses the row [id], as the kit does on Enter or a press: the palette is told to close, then the row is run.
  @visibleForTesting
  void choose(String id) {
    widget.onOpenChange(false);
    _run(id);
  }

  static List<String> _termsOf(String query) => [for (final t in query.toLowerCase().split(RegExp(r'\s+'))) if (t.isNotEmpty) t];

  /// Whether every word typed is in [row]'s words or its keywords: the kit's own rule, less the heading.
  static bool _answers(CommandDescriptor row, List<String> terms) {
    final hay = '${row.label}\n${row.keywords ?? ''}'.toLowerCase();
    return terms.every(hay.contains);
  }

  /// Everything the palette offers for what is typed.
  List<PaletteRow> _list() {
    final terms = _termsOf(_query);
    final list = ConversationsScreen.live;
    if (terms.isEmpty) return [..._recent(list), ..._actions(list, typed: false), ..._places()];
    return [
      ..._people(list, terms),
      for (final r in [..._actions(list, typed: true), ..._places(), ...(_pages ??= _settingsPages())])
        if (_answers(r.command, terms)) r,
      ..._inMessages(list),
    ];
  }

  String get _peopleGroup => 'People and circles'.t;

  PaletteRow _conversation(ConversationList list, Conversation c, String group) => PaletteRow(
        CommandDescriptor(
          id: 'c:${c.id}',
          label: c.title,
          group: group,
          // A group by its people's names too; anyone by their number or username.
          keywords: [if (c.group) for (final p in c.people) p.label, for (final p in c.people) p.address].join(' '),
          detail: c.unread ? 'Unread'.t : null,
        ),
        () => list.openConversation(c),
        icon: c.group ? Lucide.users : Lucide.userRound,
      );

  /// With nothing typed: the newest conversations, which are the ones gone back to.
  List<PaletteRow> _recent(ConversationList? list) {
    if (list == null) return const [];
    final group = 'Recent'.t;
    return [for (final c in list.every.take(CommandPalette.recentMost)) _conversation(list, c, group)];
  }

  /// Everyone and everywhere that answers what is typed: conversations, circles and their spaces, spaces of one's own,
  /// and friends and contacts not yet written to.
  List<PaletteRow> _people(ConversationList? list, List<String> terms) {
    final group = _peopleGroup;
    final out = <PaletteRow>[];
    // Who has a conversation already, by their number's digits or their username.
    final written = <String>{};
    String keyOf(String address) => address.startsWith('@') ? address.toLowerCase() : numberKey(address);
    if (list != null) {
      for (final c in list.every) {
        if (c.people.length == 1 && c.groupId == null) written.add(keyOf(c.people.first.address));
        final hay = _hay[c] ??= '${c.title}\n${[for (final p in c.people) '${p.label} ${p.address}'].join(' ')}'.toLowerCase();
        if (terms.every(hay.contains)) out.add(_conversation(list, c, group));
      }
    }
    final voice = Voice.instance;
    String? standing(bool live, int unread) => live ? 'In a call'.t : (unread > 0 ? '{n} unread'.tf({'n': unread}) : null);
    for (final c in Circles.instance.all) {
      final channels = c.channels;
      out.add(PaletteRow(
        CommandDescriptor(id: 'circle:${c.seed}', label: c.name, group: group, detail: standing(channels.any(voice.live), Circles.instance.unread(c)) ?? 'Circle'.t),
        () => _shell.openCircle(c),
        icon: Lucide.circle,
      ));
      for (final v in channels) {
        // A circle's space by its own name, and by its circle's: where it is, said at the row's end.
        out.add(PaletteRow(
          CommandDescriptor(id: 'space:${v.seed}', label: v.name, group: group, keywords: c.name, detail: c.name),
          () => _shell.openSpace(v),
          icon: v.hasVoice ? LucideMore.headphones : Lucide.hash,
        ));
      }
    }
    if (list != null) {
      // Spaces of one's own, which stand in Messages among the conversations (a group's is its conversation).
      for (final v in voice.channels) {
        if (!v.hangout || v.circle != null || voice.archived(v)) continue;
        out.add(PaletteRow(
          CommandDescriptor(id: 'space:${v.seed}', label: v.name, group: group, detail: standing(voice.live(v), voice.unreadIn(v)) ?? 'Space'.t),
          () => list.openSpace(v),
          icon: v.hasVoice ? LucideMore.headphones : Lucide.hash,
        ));
      }
    }
    // Friends by username with no conversation yet: writing to one starts it.
    for (final b in Buddies.instance.shownFriends) {
      final address = '@${b.username}';
      if (!written.add(keyOf(address))) continue;
      out.add(PaletteRow(
        CommandDescriptor(id: 'person:$address', label: b.shown, group: group, keywords: '$address ${b.username}', detail: address),
        () => unawaited(_write(Person(address: address, name: b.shown))),
        icon: Lucide.userRound,
      ));
    }
    // The phone's contacts that answered this search, less those written to already.
    if (_contactsFor == _query) {
      var n = 0;
      for (final c in _contacts) {
        final address = c['address'] ?? '';
        if (address.isEmpty || n >= CommandPalette.contactsMost || !written.add(keyOf(address))) continue;
        n++;
        final name = c['name'];
        out.add(PaletteRow(
          CommandDescriptor(id: 'person:$address', label: name == null || name.isEmpty ? address : name, group: group, keywords: address, detail: 'Contacts'.t),
          () => unawaited(_write(Person(address: address, name: name, photo: c['photo']))),
          icon: Lucide.userRound,
        ));
      }
    }
    final found = [for (final r in out) if (_answers(r.command, terms)) r];
    if (found.length <= CommandPalette.peopleMost) return found;
    // More than anyone reads down: the names that start with what was typed are kept before the rest are cut.
    bool leads(PaletteRow r) => r.command.label.toLowerCase().startsWith(terms.first);
    return [...found.where(leads), ...found.where((r) => !leads(r))].take(CommandPalette.peopleMost).toList();
  }

  /// Opens the conversation with [person], made where there is none yet, as a press on them in Contacts does.
  Future<void> _write(Person person) async {
    try {
      final thread = await Sms.instance.threadFor([person.address]);
      if (_shell.mounted) _shell.openThread(thread, [person]);
    } catch (e) {
      if (_shell.mounted) toast(_shell.context, 'Couldn\'t open that conversation: $e', tone: GlacierToastTone.danger);
    }
  }

  /// What can be done from here. With nothing typed, the ones worth a look; once something is typed, the commands that
  /// are a key's alone as well (Next conversation, Back and the like), each with the keys it is on.
  List<PaletteRow> _actions(ConversationList? list, {required bool typed}) {
    final group = 'Do'.t;
    final keys = Keys.instance;
    final shell = _shell;
    PaletteRow row(String id, String label, LucideIcon icon, VoidCallback run, {String? detail, String? keywords, KeyCommand? on, bool disabled = false}) =>
        PaletteRow(CommandDescriptor(id: id, label: label, group: group, band: 1, detail: detail, keywords: keywords, shortcut: on == null ? null : keys.of(on)?.label, disabled: disabled), run, icon: icon);
    PaletteRow key(KeyCommand c, LucideIcon icon) => row('key:${c.name}', keyCommandLabel(c), icon, () => shell.runCommand(c), on: c);

    final out = <PaletteRow>[row('do:new-message', 'New message'.t, Lucide.messageSquarePlus, shell.compose, keywords: 'New chat'.t)];
    if (list != null) {
      // What the Mark all read key runs, with how many it would read: listed, but not run, with nothing unread.
      final unread = list.unreadShown;
      out.add(row('do:mark-read', 'Mark all read'.t, Lucide.checkCheck, () => shell.runCommand(KeyCommand.markRead),
          detail: unread > 0 ? '{n} unread'.tf({'n': unread}) : null, keywords: 'Mark all as read'.t, on: KeyCommand.markRead, disabled: unread == 0));
      // The plugins' rows under the list's search: the cleaner's Clean up, while there is something to clean.
      for (final a in list.quickActions) {
        out.add(row('do:plugin:${a.label}', a.label.t, a.icon, a.press));
      }
    }
    out.add(row('do:feedback', 'Share feedback'.t, LucideMore.messageSquareWarning, () => FeedbackButton.open(shell.context)));

    // The conversation open: its person rung, and it archived or muted, as its own buttons and its menu do.
    final open = list == null || shell.thread == null ? null : list.every.where((c) => c.id == shell.thread).firstOrNull;
    if (list != null && open != null) {
      final name = open.title;
      final friend = Sms.callsHere ? callableFriend(open.people, group: open.group) : null;
      if (friend != null) {
        out.add(row('do:call', 'Call {name}'.tf({'name': name}), LucideMore.phoneCall, () => unawaited(callFriend(shell.context, friend, video: false, shell: shell)), keywords: 'Voice call'.t));
        out.add(row('do:video-call', 'Video call {name}'.tf({'name': name}), Lucide.video, () => unawaited(callFriend(shell.context, friend, video: true, shell: shell))));
      } else if (!Sms.remote && !open.group && open.people.isNotEmpty && !open.people.first.address.startsWith('@')) {
        // A number, on the phone itself: its dialler, as the conversation's Call button.
        out.add(row('do:call', 'Call {name}'.tf({'name': name}), Lucide.phone, () => unawaited(Sms.instance.dial(open.people.first.address))));
      }
      out.add(row('do:archive', 'Archive {name}'.tf({'name': name}), Lucide.archive, () => unawaited(list.archive(open))));
      out.add(open.muted
          ? row('do:mute', 'Unmute {name}'.tf({'name': name}), Lucide.bell, () => unawaited(list.mute(open)))
          : row('do:mute', 'Mute {name}'.tf({'name': name}), GhostIcons.bellOff, () => unawaited(list.mute(open)), keywords: 'Mute notifications'.t));
    }

    // In a call: its keys' commands.
    if (Voice.instance.session != null) {
      for (final (c, icon) in const [(KeyCommand.toggleMute, Lucide.mic), (KeyCommand.toggleDeafen, LucideMore.headphoneOff), (KeyCommand.leaveCall, LucideMore.phoneOff), (KeyCommand.miniWindow, LucideMore.pictureInPicture)]) {
        if (Keys.offered(c)) out.add(key(c, icon));
      }
    }

    // Tor and the VPN, where this device has them: each row names what choosing it changes to.
    if (TorChip.offered(_tunnel)) {
      final on = _tunnel.way == TunnelWay.tor;
      out.add(row('do:tor', on ? 'Turn Tor off'.t : 'Turn Tor on'.t, Lucide.onion, () => unawaited(_tor(!on)), keywords: on ? 'Through Tor'.t : 'Route through Tor'.t));
    }
    if (_vpn.offered) {
      final on = _vpn.wanted || _vpn.on;
      out.add(row('do:vpn', on ? 'Turn the VPN off'.t : 'Turn the VPN on'.t, Lucide.globe, () => unawaited(on ? _vpn.turnOff() : _vpn.turnOn())));
    }

    if (typed) {
      out.add(key(KeyCommand.search, Lucide.search));
      if (list != null && list.order.isNotEmpty) {
        out.add(key(KeyCommand.nextChat, Lucide.arrowDown));
        out.add(key(KeyCommand.previousChat, Lucide.arrowUp));
      }
      if (shell.pageOpen) out.add(key(KeyCommand.closePage, Lucide.x));
      if (shell.canToggleSide) out.add(key(KeyCommand.toggleSidebar, Lucide.panelLeft));
      if (shell.history.canBack) out.add(key(KeyCommand.back, Lucide.arrowLeft));
      if (shell.history.canForward) out.add(key(KeyCommand.forward, Lucide.arrowRight));
    }
    return out;
  }

  /// Goes through Tor, or stops: what the title strip's onion does (lib/ui/tor_chip.dart), saying why where it can't.
  Future<void> _tor(bool on) async {
    final problem = await chooseTunnel(_shell.mounted ? _shell.context : null, on ? TunnelWay.tor : TunnelWay.off, tunnel: _tunnel);
    if (problem != null && _shell.mounted) toast(_shell.context, tunnelSays(problem), tone: GlacierToastTone.danger);
  }

  /// The app's places, each with the keys it is on: the rail's rings, and the two of Settings' pages that have keys.
  List<PaletteRow> _places() {
    final group = 'Go to'.t;
    final keys = Keys.instance;
    final shell = _shell;
    PaletteRow place(String id, String label, LucideIcon icon, VoidCallback run, [KeyCommand? on]) =>
        PaletteRow(CommandDescriptor(id: 'go:$id', label: label, group: group, band: 2, shortcut: on == null ? null : keys.of(on)?.label), run, icon: icon);
    return [
      place('new', 'Start something new'.t, Lucide.plus, () => shell.go('new'), KeyCommand.newChat),
      place('messages', 'Messages'.t, Lucide.messageSquare, () => shell.go('messages'), KeyCommand.messages),
      place('contacts', 'Contacts'.t, Lucide.users, () => shell.go('contacts'), KeyCommand.contacts),
      place('archive', 'Archive'.t, Lucide.archive, () => shell.go('archive'), KeyCommand.archive),
      place('voice', 'Spaces'.t, LucideMore.headphones, () => shell.go('voice'), KeyCommand.voice),
      // The wallet's own page, where the rail has its ring: not in the App Store build.
      if (!StoreBuild.on) place('wallet', 'Wallet'.t, LucideMore.wallet, shell.openWallet),
      place('settings', 'Settings'.t, Lucide.settings, shell.settings, KeyCommand.settings),
      // Only the places this device has (Keys.offered): no Plugins in a browser.
      if (Keys.offered(KeyCommand.plugins)) place('plugins', 'Plugins'.t, Lucide.puzzle, () => shell.settings('plugins'), KeyCommand.plugins),
      place('shortcuts', 'Keyboard shortcuts'.t, LucideMore.keyboard, () => shell.settings('shortcuts'), KeyCommand.shortcuts),
    ];
  }

  SettingsModel get _model => _modelHeld ??= SettingsModel(AppState.of(context));
  SettingsModel? _modelHeld;

  /// Settings' pages by name, as this device has them: each section in its list, and each part of a section's page
  /// (Notifications, Keyboard shortcuts), opened by the id `settings('…')` takes. Listed once a name is typed.
  List<PaletteRow> _settingsPages() {
    final group = 'Go to'.t;
    final model = _model;
    final sections = [for (final s in settingsSections) if (settingsHere(s, model) && (s.listed || s.inside != null)) s];
    // The places have these already, with their keys.
    final said = <String>{'Settings'.t, 'Plugins'.t, 'Keyboard shortcuts'.t};
    final out = <PaletteRow>[];
    // A section before the parts of its page, so of two with one name the section's own row is the one kept.
    for (final s in [...sections.where((s) => s.inside == null), ...sections.where((s) => s.inside != null)]) {
      if (!said.add(s.label)) continue;
      final icon = s.icon;
      out.add(PaletteRow(
        CommandDescriptor(id: 'settings:${s.id}', label: s.label, group: group, band: 2, keywords: 'Settings'.t, detail: 'Settings'.t),
        () => _shell.settings(s.id),
        icon: icon is AppIcon ? icon.icon : Lucide.settings,
      ));
    }
    return out;
  }

  /// Conversations whose newest message, or what is half written in them, says what is typed: what the list's search
  /// field finds beyond the names. Each opens its conversation, where that message is the one at the foot.
  List<PaletteRow> _inMessages(ConversationList? list) {
    if (list == null || _query.length < CommandPalette.messagesFrom) return const [];
    final group = 'In messages'.t;
    final q = fold(_query);
    return [
      for (final c in list.saying(_query).take(CommandPalette.messagesMost))
        PaletteRow(
          CommandDescriptor(
            id: 'm:${c.id}',
            label: around(fold(c.snippet).contains(q) ? c.snippet : (c.draft ?? c.snippet), _query),
            group: group,
            band: 3,
            // What was typed, so the kit keeps the row where the message says it another way (a curly apostrophe).
            keywords: _query,
            detail: c.title,
          ),
          () => list.openConversation(c),
          icon: Lucide.messageSquare,
        ),
    ];
  }

  /// [said] on one line, begun a few words before where [query] is found in it, so a hit far into a long message is
  /// in sight on the row.
  @visibleForTesting
  static String around(String said, String query) {
    final flat = said.replaceAll(RegExp(r'\s+'), ' ').trim();
    final at = fold(flat).indexOf(fold(query.trim()));
    if (at <= 32 || at >= flat.length) return flat;
    final from = flat.lastIndexOf(' ', at - 16);
    return '…${flat.substring(from < 0 ? at - 16 : from + 1)}';
  }

  // --- choosing --------------------------------------------------------------------------------------------------------

  void _run(String id) => _rows[id]?.run();

  @override
  Widget build(BuildContext context) {
    if (!widget.open) {
      _modelHeld?.dispose();
      _modelHeld = null;
    }
    // Made only while it is up: closed, the kit is given nothing and nothing is read.
    final rows = widget.open ? _list() : const <PaletteRow>[];
    // Two rows of one id (a space listed twice) are one: the first.
    final byId = <String, PaletteRow>{};
    for (final r in rows) {
      byId.putIfAbsent(r.id, () => r);
    }
    if (widget.open) _rows = byId;
    return GlacierCommandPalette(
      key: const ValueKey('quick-switcher'),
      open: widget.open,
      onOpenChange: widget.onOpenChange,
      // Its keys are Settings' to change (lib/keys.dart), not the kit's own Cmd+K.
      shortcut: false,
      placeholder: 'Search or run a command…'.t,
      emptyLabel: const Tr('Nothing found'),
      commands: [for (final r in byId.values) r.command],
      onQueryChange: _typed,
      onRun: _run,
      leading: (context, command) {
        final icon = byId[command.id]?.icon;
        return icon == null ? null : AppIcon(icon, size: 18);
      },
    );
  }
}
