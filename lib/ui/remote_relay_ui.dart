import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../l10n/words.dart';
import '../relay_host/hosting.dart';
import '../relay_host/relay_stats.dart';
import '../relay_host/remote_relay.dart';
import 'common.dart';
import 'host_relay.dart';

/// Settings › Host Relay › Manage a relay on another device (docs/CIRCLE_RELAYS.md, section 9; Matt, 2026-12-06: his
/// home server behind CGNAT, with an 8 TB drive): the relays on other devices this app manages, and pairing with one
/// by the code its headless relay prints. Each opens on the same wizard and dashboard as the relay on this device
/// ([HostRelayPane], on a [RemoteRelay]).
class RemoteRelaysSection extends StatelessWidget {
  const RemoteRelaysSection({super.key, this.relays, this.circles = hostCirclesNow});

  /// The relays managed from here: the app's own unless a test gives others.
  final RemoteRelays? relays;
  final List<HostCircle> Function() circles;

  @override
  Widget build(BuildContext context) {
    final relays = this.relays ?? RemoteRelays.instance;
    return ListenableBuilder(
      listenable: relays,
      builder: (context, _) => PaneSection(
        key: const ValueKey('host-other-devices'),
        title: 'Other devices',
        description: const Tr('A relay on a home server or another computer, set up and watched from here. Nothing is opened on its network.'),
        children: [
          for (final p in relays.all)
            SettingRow(
              key: ValueKey('host-remote-${p.relay.length > 8 ? p.relay.substring(0, 8) : p.relay}'),
              icon: const AppIcon(Lucide.hardDrive, size: 18),
              label: p.label,
              onPress: () => push<void>(context, (_) => RemoteRelayPage(relays: relays, paired: p, circles: circles)),
            ),
          SettingRow(
            key: const ValueKey('host-manage-other'),
            icon: const AppIcon(Lucide.plus, size: 18),
            label: 'Manage a relay on another device',
            onPress: () => push<void>(context, (_) => RemoteRelayPairPage(relays: relays, circles: circles)),
          ),
        ],
      ),
    );
  }
}

Widget _page(BuildContext context, String title, List<Widget> children) {
  final t = context.tokens;
  return GhostPage(
    title: title,
    body: ListView(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
      children: [PaneBody(children: children)],
    ),
  );
}

/// Pairing with a relay on another device: start it there, and type the code it prints.
class RemoteRelayPairPage extends StatefulWidget {
  const RemoteRelayPairPage({super.key, required this.relays, this.circles = hostCirclesNow});
  final RemoteRelays relays;
  final List<HostCircle> Function() circles;

  @override
  State<RemoteRelayPairPage> createState() => _RemoteRelayPairPageState();
}

class _RemoteRelayPairPageState extends State<RemoteRelayPairPage> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final before = {for (final p in widget.relays.all) p.relay};
    final problem = await widget.relays.pair(_code.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem == null ? null : _said(problem);
    });
    if (problem != null) return;
    final paired = widget.relays.all.where((p) => !before.contains(p.relay)).firstOrNull ?? widget.relays.all.lastOrNull;
    if (paired == null) return;
    final navigator = Navigator.of(context);
    navigator.pop();
    unawaited(pushOn<void>(navigator, context, (_) => RemoteRelayPage(relays: widget.relays, paired: paired, circles: widget.circles)));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return _page(context, 'Manage a relay on another device'.t, [
      PaneSection(
        title: 'Pair with it',
        description: const Tr('Start the relay on the other device, such as a home server. It prints a pairing code: type it here. It works behind CGNAT, with no port opened.'),
        footer: _problem == null ? null : Text(_problem!, key: const ValueKey('host-pair-problem')),
        children: [
          SettingRowBox(
            child: GlacierInput(key: const ValueKey('host-pair-code'), controller: _code, placeholder: 'Pairing code'.t, ariaLabel: 'Pairing code'.t, autoCorrect: false, size: GlacierFieldSize.md, onSubmitted: (_) => _pair()),
          ),
        ],
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: t.space(2)),
        child: Row(children: [const Spacer(), InkButton(key: const ValueKey('host-pair'), label: 'Pair', onPressed: _busy ? null : _pair)]),
      ),
    ]);
  }
}

/// A relay on another device: the wizard until it is set up, the dashboard after, asked for over the official relays;
/// and a way to stop managing it from here.
class RemoteRelayPage extends StatefulWidget {
  const RemoteRelayPage({super.key, required this.relays, required this.paired, this.circles = hostCirclesNow, this.now});
  final RemoteRelays relays;
  final PairedRelay paired;
  final List<HostCircle> Function() circles;
  final DateTime Function()? now;

  @override
  State<RemoteRelayPage> createState() => _RemoteRelayPageState();
}

class _RemoteRelayPageState extends State<RemoteRelayPage> {
  late final RemoteRelay _relay = widget.relays.open(widget.paired);

  @override
  void dispose() {
    _relay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _page(context, widget.paired.label, [
      ListenableBuilder(
        listenable: _relay,
        builder: (context, _) {
          if (!_relay.reached) {
            return PaneSection(children: [
              SettingRow(
                key: const ValueKey('host-remote-reaching'),
                icon: const AppIcon(Lucide.hardDrive, size: 18),
                label: _relay.state == HostState.failed ? _said(_relay.problem ?? RemoteRelay.unreached) : 'Reaching it…'.t,
                hint: _relay.state == HostState.failed ? const Tr('It answers over Uplink\'s relays while it runs.') : null,
                onPress: _relay.state == HostState.failed ? () => unawaited(_relay.refresh()) : null,
              ),
            ]);
          }
          return HostRelayPane(host: _relay, circles: widget.circles, now: widget.now);
        },
      ),
      PaneSection(children: [
        SettingRow(
          key: const ValueKey('host-remote-forget'),
          icon: const AppIcon(Lucide.unlink, size: 18),
          label: 'Stop managing it from here',
          hint: const Tr('It keeps running as it is.'),
          onPress: () {
            widget.relays.forget(widget.paired.relay);
            Navigator.of(context).pop();
          },
        ),
      ]),
    ]);
  }
}

/// A problem a relay on another device (lib/relay_host/remote_relay.dart) said, in the screens' language where it is
/// one of its own; what the link said, as it said it.
String _said(String problem) => switch (problem) {
      RemoteRelays.noCode => 'Type the code your relay printed.'.t,
      RemoteRelays.noLink => 'This build can\'t pair with a relay on another device yet.'.t,
      RemoteRelay.noLink => 'This build can\'t manage a relay on another device yet.'.t,
      RemoteRelay.unreached => 'It can\'t be reached just now.'.t,
      _ => problem,
    };
