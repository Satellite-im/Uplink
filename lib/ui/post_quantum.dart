/// Settings › Security › Encryption method (docs/POST_QUANTUM.md; Matt, 2026-12-05: "Design it and offer it in settings as an
/// encryption method explain the extra cost"): Standard (P-256) or Post-quantum (ML-KEM-768 beside P-256), what each
/// is, what post-quantum costs, and what it covers. Post-quantum is the default since 0.13.18 (Matt, 2026-12-05: "Yes
/// make it the default"; Net.postQuantumIn).
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../l10n/words.dart';
import '../net/net.dart';
import 'common.dart';

/// Whether post-quantum is in use on this device: its own choice, or another device of the account's.
bool postQuantumInUse([Net? net]) {
  final n = net ?? Net.instance;
  return n.postQuantum || n.postQuantumElsewhere;
}

/// The section's state line: the method in use.
String encryptionMethodSummary([Net? net]) => postQuantumInUse(net) ? 'Post-quantum'.t : 'Standard'.t;

/// Sets this device's method and says so; nothing when it is already that.
void chooseEncryptionMethod(BuildContext? context, bool postQuantum, {Net? net}) {
  final n = net ?? Net.instance;
  if (n.postQuantum == postQuantum) return;
  n.setPostQuantum(postQuantum);
  if (context != null && context.mounted) {
    try {
      toast(context, postQuantum ? 'Messages are sealed post-quantum from now on'.t : 'Messages are sealed the standard way from now on'.t);
    } catch (_) {}
  }
}

/// The page: the two methods (their marks and the footnote following the choice as it changes), what post-quantum
/// costs, and what it covers. Its cards and rows are the page's own widgets, so Settings' search finds them
/// ([pageEntries]). [net] is the app's own unless a test gives one.
List<Widget> encryptionMethodPage({Net? net}) {
  final n = net ?? Net.instance;
  return [
    PaneSection(
      title: 'Method',
      description: const Tr('Every message to a friend, and every copy to your own devices, is sealed under a key made for it alone, and the key is deleted after. This is how that key is agreed.'),
      footer: _MethodFootnote(net: n),
      children: [
        SettingRow(
          key: const ValueKey('pq-standard'),
          icon: const AppIcon(Lucide.lock, size: 18),
          label: 'Standard',
          hint: const Tr('P-256 key agreement and AES-256-GCM, with forward secrecy. The smallest messages. A quantum computer, if one is ever built, could open messages recorded today.'),
          control: _Mark(net: n, postQuantum: false),
          onPress: () => _choose(n, false),
        ),
        SettingRow(
          key: const ValueKey('pq-on'),
          icon: const AppIcon(Lucide.squareRadical, size: 18),
          label: 'Post-quantum',
          hint: const Tr('Adds ML-KEM-768, the US post-quantum standard (FIPS 203), beside P-256. Opening a message needs both, so messages recorded today stay sealed even against a quantum computer. Used with friends whose devices all have this version of Uplink or newer.'),
          control: _Mark(net: n, postQuantum: true),
          onPress: () => _choose(n, true),
        ),
      ],
    ),
    _costSection,
    _coversSection,
  ];
}

/// A row's press: chooses, and says so where the row is drawn (the press has no context of its own).
void _choose(Net n, bool postQuantum) => chooseEncryptionMethod(_MarkState.drawn, postQuantum, net: n);

/// The check mark beside the method in use, following the choice.
class _Mark extends StatefulWidget {
  const _Mark({required this.net, required this.postQuantum});
  final Net net;
  final bool postQuantum;

  @override
  State<_Mark> createState() => _MarkState();
}

class _MarkState extends State<_Mark> {
  /// Where a mark is drawn now: the page's context for the toast a press shows.
  static BuildContext? drawn;

  @override
  Widget build(BuildContext context) {
    drawn = context;
    final t = context.tokens;
    return ListenableBuilder(
      listenable: widget.net,
      builder: (context, _) => widget.net.postQuantum == widget.postQuantum ? AppIcon(Lucide.check, size: 18, color: t.color('app-ink')) : const SizedBox(width: 18, height: 18),
    );
  }

  @override
  void dispose() {
    if (drawn == context) drawn = null;
    super.dispose();
  }
}

/// The method card's footnote: who else's choice counts, or that another of your devices has it on.
class _MethodFootnote extends StatelessWidget {
  const _MethodFootnote({required this.net});
  final Net net;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: net,
        builder: (context, _) => !net.postQuantum && net.postQuantumElsewhere
            ? const Tr('Another of your devices is set to Post-quantum, so this one uses it too. Set that device to Standard as well to stop.')
            : const Tr('Post-quantum is the default. Messages between you and a friend use it if either of you has it, so Standard saves data only with friends who chose Standard too. One of your devices on Post-quantum covers all of them.'),
      );
}

/// What post-quantum costs: bigger messages, a key each day, more data but no slower.
final _costSection = PaneSection(
  title: 'What post-quantum costs',
  description: const Tr('Only with friends it is in use with. Nothing changes for anyone else.'),
  children: [
    SettingRow(
      key: const ValueKey('pq-cost-size'),
      icon: const AppIcon(Lucide.hardDrive, size: 18),
      label: 'Bigger messages',
      hint: const Tr('About 1.1 KB more for each device a message is sealed for. A short text to a friend with a phone and a computer grows from about 0.5 KB to 2.7 KB, and its copy to your other device by 1.1 KB. Still far below the 60 KB the relay carries.'),
    ),
    SettingRow(
      key: const ValueKey('pq-cost-key'),
      icon: const AppIcon(Lucide.keyRound, size: 18),
      label: 'A key each day',
      hint: const Tr('Each of your devices sends each friend a 1.6 KB key once a day, until all their devices have it.'),
    ),
    SettingRow(
      key: const ValueKey('pq-cost-data'),
      icon: const AppIcon(Lucide.gauge, size: 18),
      label: 'More data, not slower',
      hint: const Tr('A hundred messages a day with such a friend come to about 220 KB more data a day, and the relay keeps bigger messages for a device that is away. Sealing and opening take a few milliseconds more for each device, and happen away from the screen, so nothing feels slower.'),
    ),
  ],
);

/// What post-quantum covers, and what it doesn't yet.
final _coversSection = PaneSection(
  title: 'What it covers',
  children: [
    SettingRow(
      key: const ValueKey('pq-covers'),
      icon: const AppIcon(Lucide.info, size: 18),
      label: 'Messages with friends and your own devices',
      hint: const Tr('Texts, friend requests, calls being set up, and groups of friends. Not yet circles, the sound and picture of calls, or texts over SMS and LoRa, which stay standard. Your account\'s own key, which proves who you are, is still P-256: it can\'t open old messages, and no quantum computer exists today to pretend to be you with it.'),
    ),
  ],
);
