/// "Your relays" on Settings › Routes › Relay server (Matt, 2026-12-06: "i'd like to have a section to add more relays
/// in the settings ... we'll simply have people manually add their relays for now"): the relays added by hand
/// (lib/net/added_relays.dart), each with how it answers and whether it is in use, pressed to move to it as the title
/// bar's pill does, and a field to add another, checked before it is kept.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/added_relays.dart';
import '../net/net.dart';
import '../net/relay_choice.dart' show tidyRelayAddress;
import 'common.dart';
import 'relay_host_section.dart' show decideRelay;

/// How an added relay stands, in a line: in use, how long it took to answer and whether it passes messages to Uplink's
/// relays, or not answering.
String addedRelayWords(AddedRelayStatus? s, {required bool inUse}) {
  final parts = <String>[
    if (inUse) 'In use'.t,
    if (s == null)
      'Asking…'.t
    else if (!s.up)
      'Not answering'.t
    else ...[
      if (s.ms != null) 'Answers in {ms} ms'.tf({'ms': s.ms}),
      s.talks ? 'Linked with other relays'.t : 'Not linked with other relays'.t,
    ],
  ];
  return parts.join(' · ');
}

/// Moves to the added relay at [url] where the person says yes ([Net.useRelay], asked first with what moving means),
/// and says how that went.
Future<void> useAddedRelay(BuildContext context, String url, {Net? net}) async {
  final n = net ?? Net.instance;
  if (tidyRelayAddress(n.hubUrl) == url) return;
  final r = await n.useRelay(url, decide: (u, check) => decideRelay(context, u, check));
  if (!context.mounted || r.declined) return;
  toast(context, r.problem ?? 'Using {relay}'.tf({'relay': AddedRelays.hostOf(url)}), tone: r.problem == null ? GlacierToastTone.neutral : GlacierToastTone.danger);
}

class AddedRelaysBox extends StatefulWidget {
  const AddedRelaysBox({super.key, this.relays, this.net});

  /// The app's own unless a test gives them.
  final AddedRelays? relays;
  final Net? net;

  @override
  State<AddedRelaysBox> createState() => _AddedRelaysBoxState();
}

class _AddedRelaysBoxState extends State<AddedRelaysBox> {
  late final AddedRelays _relays = widget.relays ?? AddedRelays.instance;
  late final Net _net = widget.net ?? Net.instance;
  final _address = TextEditingController();
  bool _adding = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _relays.addListener(_changed);
    _net.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _relays.removeListener(_changed);
    _net.removeListener(_changed);
    _address.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_adding || _address.text.trim().isEmpty) return;
    setState(() {
      _adding = true;
      _problem = null;
    });
    final problem = await _relays.add(_address.text);
    if (!mounted) return;
    setState(() {
      _adding = false;
      _problem = problem;
    });
    if (problem == null) {
      _address.clear();
      toast(context, 'Relay added'.t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final inUse = tidyRelayAddress(_net.hubUrl);
    final urls = _relays.urls;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      for (final url in urls)
        SettingRow(
          key: ValueKey('added-relay-$url'),
          icon: AppIcon(url == inUse ? Lucide.circleCheck : Lucide.hardDrive, size: 18),
          label: AddedRelays.hostOf(url),
          hint: Text(addedRelayWords(_relays.statusOf(url), inUse: url == inUse)),
          onPress: url == inUse ? null : () => unawaited(useAddedRelay(context, url, net: _net)),
          value: RowAction(key: ValueKey('added-relay-remove-$url'), onPress: () => _relays.remove(url), child: const Tr('Remove')),
        ),
      if (urls.isNotEmpty) SizedBox(height: t.space(2)),
      GlacierInput(
        key: const ValueKey('added-relay-address'),
        controller: _address,
        placeholder: 'relay.example.com'.t,
        ariaLabel: 'A relay server\'s address to add',
        inputMode: TextInputType.url,
        size: GlacierFieldSize.md,
        onSubmitted: (_) => _add(),
      ),
      if (_problem != null)
        Padding(
          padding: EdgeInsets.only(top: t.space(2)),
          child: Text(_problem!, key: const ValueKey('added-relay-problem'), style: pageText(t, t.fontSize('sm'), color: t.color('app-danger'))),
        ),
      SizedBox(height: t.space(2)),
      SettingRow(
        key: const ValueKey('added-relay-add'),
        icon: _adding ? const GhostSpinner(size: 18) : const AppIcon(Lucide.plus, size: 18),
        label: _adding ? 'Checking it answers…'.t : 'Add a relay'.t,
        hint: const Tr('It\'s kept here only once an Uplink relay answers at the address. Adding it doesn\'t move you to it.'),
        onPress: _adding ? null : _add,
      ),
    ]);
  }
}
