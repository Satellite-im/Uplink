/// "Run a relay, earn Stardust" (Matt, 2026-12-03, "community-run relays with rewards", paid in Stardust;
/// lib/net/relay_rewards.dart, relay/lib/rewards.dart): how a relay is paid, what a keeper sets on theirs, the claim, and
/// the relays earning now. Opened from Settings › Routes › Relay server.
library;

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../net/net.dart';
import '../net/relay_rewards.dart';
import 'common.dart';
import '../l10n/words.dart';

class CommunityRelaysScreen extends StatefulWidget {
  const CommunityRelaysScreen({super.key, this.rewards});

  /// Where the list and the claim go: Uplink's relay where null (a test gives its own).
  final RelayRewards? rewards;

  @override
  State<CommunityRelaysScreen> createState() => _CommunityRelaysScreenState();
}

class _CommunityRelaysScreenState extends State<CommunityRelaysScreen> {
  late final RelayRewards _rewards = widget.rewards ?? RelayRewards();
  final _hub = TextEditingController();
  RewardRules _rules = const RewardRules();
  List<RewardedRelay>? _relays;
  String? _why;
  bool _claiming = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void dispose() {
    _hub.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    try {
      final got = await _rewards.list();
      if (!mounted) return;
      setState(() {
        _rules = got.rules;
        _relays = got.relays;
        _why = null;
      });
    } catch (e) {
      if (mounted) setState(() => _why = '$e');
    }
  }

  Future<void> _claim() async {
    final signer = Net.instance.hub?.signer;
    if (signer == null) return toast(context, 'Sign in first.'.t);
    if (_hub.text.trim().isEmpty) return toast(context, 'Your relay\'s address first, like wss://relay.example.com/hub.'.t);
    setState(() => _claiming = true);
    try {
      final got = await _rewards.claim(hub: _hub.text, signer: signer);
      if (!mounted) return;
      toast(context, '{host} is yours. It earns from today.'.tf({'host': got.host}), tone: GlacierToastTone.success);
      _hub.clear();
      await _read();
    } catch (e) {
      if (mounted) toast(context, '$e', tone: GlacierToastTone.danger);
    } finally {
      if (mounted) setState(() => _claiming = false);
    }
  }

  String _mb(int bytes) => bytes < (1 << 20) ? '${(bytes / 1024).toStringAsFixed(0)} KB' : '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget icon(LucideIcon i) => AppIcon(i, size: 18);
    final id = Net.instance.hub?.signer.id ?? '';
    final mono = pageText(t, t.fontSize('sm'), mono: true);
    final lines = 'GHOST_FED=open\nGHOST_PUBLIC_HUB=wss://your.relay.example/hub\nGHOST_REWARD_TO=${id.isEmpty ? '<your Uplink id>' : id}';
    final r = _rules;
    return GhostPage(
      key: const ValueKey('community-relays'),
      title: 'Run a relay, earn Stardust'.t,
      body: ListView(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(4), t.space(2), t.space(4), t.space(8) + MediaQuery.paddingOf(context).bottom),
        children: [
          PaneBody(children: [
            PaneSection(
              title: 'How it pays',
              description: Text('{daily} Stardust a day for a relay that is up {up}% of the time, and {per} more for each {step} it carries for people on Uplink\'s relay, up to {most} a day. Paid each morning for the day before.'.tf({
                'daily': '${r.daily}',
                'up': '${(r.up * 100).round()}',
                'per': '${r.perStep}',
                'step': _mb(r.step),
                'most': '${r.most}',
              })),
              footer: const Tr('What a relay carried is counted by Uplink\'s relay itself, from the messages it passes to it and takes from it. A relay sees which installs talk and when, never what they say.'),
              children: const [],
            ),
            PaneSection(
              title: 'Your relay',
              description: const Tr('Run the relay on a server of yours (the guide is in Help, Running your own relay), add these lines to its settings and restart it. Then claim it here.'),
              children: [
                SettingRowBox(child: Text(lines, key: const ValueKey('reward-lines'), style: mono)),
                SettingRow(
                  icon: icon(Lucide.copy),
                  label: 'Copy these lines',
                  onPress: () async {
                    await Clipboard.setData(ClipboardData(text: lines));
                    if (context.mounted) toast(context, 'Copied.'.t, tone: GlacierToastTone.success);
                  },
                ),
                SettingRowBox(child: GlacierInput(key: const ValueKey('reward-hub'), controller: _hub, ariaLabel: 'Your relay\'s address'.t, placeholder: 'wss://relay.example.com/hub', size: GlacierFieldSize.md, onSubmitted: (_) => _claim())),
                SettingRow(key: const ValueKey('reward-claim'), icon: icon(Lucide.circleCheck), label: 'Claim my relay', disabled: _claiming || id.isEmpty, onPress: _claim),
              ],
            ),
            PaneSection(
              key: const ValueKey('reward-relays'),
              title: 'Relays earning now',
              children: [
                if (_why != null)
                  SettingRowBox(child: Text(_why!))
                else if (_relays == null)
                  SettingRowBox(child: const Tr('Looking…'))
                else if (_relays!.isEmpty)
                  SettingRowBox(child: const Tr('None yet. Yours could be the first.'))
                else
                  for (final x in _relays!)
                    SettingRow(
                      icon: icon(x.linked ? Lucide.network : Lucide.globe),
                      label: x.host,
                      hint: Text([
                        if (x.uptime != null) 'Up {n}% today'.tf({'n': '${(x.uptime! * 100).round()}'}),
                        'Carried {n} today'.tf({'n': _mb(x.bytes)}),
                      ].join(' · ')),
                      value: Text('${x.paid} ✨'),
                    ),
              ],
            ),
          ]),
        ],
      ),
    );
  }
}
