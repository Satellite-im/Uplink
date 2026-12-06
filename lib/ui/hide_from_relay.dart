/// Hiding this device's network address from the relay too (lib/net/tunnel/tunnel.dart; Matt, 2026-12-04: "also enable
/// both the relay hop AND an option for Tor through Arti (free)"): Settings › Security › Mask my IP address, under the
/// mask's own switch. Off, through another relay (a hop), or through Tor, with how the one chosen is coming along.
///
/// Not in a browser: a browser's page can't open the proxy either way needs, nor run Tor.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/tunnel/tunnel.dart';
import '../net/tunnel/tor_state.dart';
import 'common.dart';

/// Whether this device can hide its address from the relay at all: not in a browser.
bool hideFromRelayOffered() => !kIsWeb;

/// What the way chosen is called, as a section's state line says it.
String tunnelWayWords(TunnelWay way) => switch (way) {
  TunnelWay.tor => 'Through Tor'.t,
  TunnelWay.hop => 'Through another relay'.t,
  TunnelWay.off => 'Don\'t hide it'.t,
};

/// What the tunnel said, in the language drawn: lib/net keeps to English, as nothing under it reads the words layer
/// (test/l10n_test.dart), so each thing it may say is named here. Anything else (Tor's own words) as it came.
String tunnelSays(String english) => switch (english) {
  'Type a relay\'s address, like relay.example.com.' => 'Type a relay\'s address, like relay.example.com.'.t,
  'That\'s the relay you already use. A hop has to be another one.' => 'That\'s the relay you already use. A hop has to be another one.'.t,
  'That relay doesn\'t carry hops.' => 'That relay doesn\'t carry hops.'.t,
  'That relay doesn\'t carry hops to yours.' => 'That relay doesn\'t carry hops to yours.'.t,
  'That relay didn\'t take the hop.' => 'That relay didn\'t take the hop.'.t,
  'That relay didn\'t answer in time.' => 'That relay didn\'t answer in time.'.t,
  'That relay couldn\'t be reached.' => 'That relay couldn\'t be reached.'.t,
  'Tor isn\'t in this build of Uplink.' => 'Tor isn\'t in this build of Uplink.'.t,
  'Tor couldn\'t find its way into the network.' => 'Tor couldn\'t find its way into the network.'.t,
  'no folder to keep Tor\'s state in' => 'no folder to keep Tor\'s state in'.t,
  'Tor was given a folder it can\'t use' => 'Tor was given a folder it can\'t use'.t,
  'Tor\'s proxy couldn\'t open on this device' => 'Tor\'s proxy couldn\'t open on this device'.t,
  'Tor couldn\'t be set up' => 'Tor couldn\'t be set up'.t,
  _ => english,
};

/// How the way chosen is coming along, in words; null where there is nothing to say (off).
String? tunnelStatusWords(Tunnel tunnel) {
  final trouble = tunnel.trouble;
  if (tunnel.way == TunnelWay.off) return null;
  if (trouble != null) return tunnelSays(trouble);
  if (tunnel.way == TunnelWay.hop) return 'Going through {hop}'.tf({'hop': tunnel.hop});
  return switch (tunnel.torState) {
    TorState.ready => 'Connected through Tor'.t,
    TorState.failed => 'Tor couldn\'t find its way into the network.'.t,
    _ => 'Finding a way into Tor… {n}%'.tf({'n': tunnel.torProgress}),
  };
}

/// Chooses [way], saying how it went where there is somewhere to say it: null where it started, else why not.
Future<String?> chooseTunnel(BuildContext? context, TunnelWay way, {String? hop, Tunnel? tunnel}) async {
  final problem = await (tunnel ?? Tunnel.instance).choose(way, hop: hop);
  if (problem == null && context != null && context.mounted) {
    try {
      toast(context, switch (way) {
        TunnelWay.off => 'Your relay sees your address again'.t,
        TunnelWay.hop => 'Going through another relay'.t,
        TunnelWay.tor => 'Going through Tor'.t,
      });
    } catch (_) {}
  }
  return problem;
}

/// The section: off, through another relay (with the relay's address to type), or through Tor.
class HideFromRelaySection extends StatefulWidget implements PaneFindable {
  const HideFromRelaySection({super.key, this.tunnel});

  /// The tunnel it chooses for: the app's own unless a test gives one.
  final Tunnel? tunnel;

  /// What Settings' search finds on it: its title and its three ways (Matt, 2026-12-05: "Searching for Tor in the
  /// settings yields nothing").
  @override
  List<(String, String)> get findable => [
        ('Hide it from your relay too'.t, ''),
        ('Don\'t hide it'.t, 'Quickest. Your relay sees your address.'.t),
        ('Through another relay'.t, 'Your connection to your relay goes through a second relay first. That one sees your address but nothing you say or who you talk to; yours sees only the second relay\'s. Worth it when someone else runs it.'.t),
        ('Through Tor'.t, 'Everything Uplink connects to goes through the Tor network, so no server learns where you are, and it gets past networks that block messengers. Slower to connect, and it uses more battery.'.t),
      ];

  @override
  State<HideFromRelaySection> createState() => _HideFromRelaySectionState();
}

class _HideFromRelaySectionState extends State<HideFromRelaySection> {
  Tunnel get _tunnel => widget.tunnel ?? Tunnel.instance;
  late final _hop = TextEditingController(text: _tunnel.hop);

  /// The address field is open: "Through another relay" was pressed with no relay to go through yet.
  bool _typing = false;

  /// The way being started now, while it is.
  TunnelWay? _starting;

  /// Why the last choice didn't start, in words.
  String? _problem;

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  Future<void> _choose(TunnelWay way, {String? hop}) async {
    if (_starting != null) return;
    setState(() {
      _starting = way;
      _problem = null;
    });
    final problem = await chooseTunnel(context, way, hop: hop, tunnel: _tunnel);
    if (!mounted) return;
    setState(() {
      _starting = null;
      _problem = problem == null ? null : tunnelSays(problem);
      if (problem == null && way == TunnelWay.hop) _typing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: _tunnel,
      builder: (context, _) {
        final way = _tunnel.way;
        final torOffered = _tunnel.torOffered;
        final status = tunnelStatusWords(_tunnel);
        final troubled = _tunnel.trouble != null || _tunnel.torState == TorState.failed;
        Widget? mark(TunnelWay w) => _starting == w
            ? const GhostSpinner(size: 18)
            : way == w
            ? AppIcon(Lucide.check, size: 18, color: t.color('app-ink'))
            : null;
        Widget said(String words, {required bool bad, Key? key}) => Text(words, key: key, style: pageText(t, t.fontSize('sm'), color: t.color(bad ? 'app-danger' : 'app-ink-2')));
        final showField = _typing || way == TunnelWay.hop;
        return PaneSection(
          title: 'Hide it from your relay too',
          description: const Tr('Your relay sees your network address, as any server you connect to does. Either of these keeps it from the relay as well.'),
          footer: const Tr('Calls still go through your relay\'s call server, which sees your address for a call it carries: Tor can\'t carry live sound well. Direct is off while either is on, so calls with friends go through the relay too.'),
          children: [
            SettingRow(
              key: const ValueKey('tunnel-off'),
              icon: const AppIcon(Lucide.globe, size: 18),
              label: 'Don\'t hide it',
              hint: const Tr('Quickest. Your relay sees your address.'),
              control: mark(TunnelWay.off),
              onPress: way == TunnelWay.off ? null : () => _choose(TunnelWay.off),
            ),
            SettingRow(
              key: const ValueKey('tunnel-hop'),
              icon: const AppIcon(Lucide.network, size: 18),
              label: 'Through another relay',
              hint: const Tr('Your connection to your relay goes through a second relay first. That one sees your address but nothing you say or who you talk to; yours sees only the second relay\'s. Worth it when someone else runs it.'),
              control: _starting == TunnelWay.hop ? null : mark(TunnelWay.hop),
              onPress: way == TunnelWay.hop
                  ? null
                  : () {
                      if (_tunnel.hop.isEmpty) return setState(() => _typing = true);
                      _choose(TunnelWay.hop);
                    },
            ),
            if (showField)
              SettingRowBox(
                key: const ValueKey('tunnel-hop-box'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  GlacierInput(
                    key: const ValueKey('tunnel-hop-address'),
                    controller: _hop,
                    placeholder: 'relay.example.com'.t,
                    ariaLabel: 'The other relay\'s address',
                    inputMode: TextInputType.url,
                    autoCorrect: false,
                    size: GlacierFieldSize.md,
                    onSubmitted: (_) => _choose(TunnelWay.hop, hop: _hop.text),
                  ),
                  if (way == TunnelWay.hop && status != null) ...[SizedBox(height: t.space(2)), said(status, bad: troubled, key: const ValueKey('tunnel-hop-status'))],
                  if (_problem != null && _starting == null && _typing) ...[SizedBox(height: t.space(2)), said(_problem!, bad: true, key: const ValueKey('tunnel-problem'))],
                ]),
              ),
            if (way == TunnelWay.hop)
              SettingRow(
                key: const ValueKey('tunnel-two-hops'),
                icon: const AppIcon(Lucide.route, size: 18),
                label: 'Two hops',
                hint: const Tr('The relay you go through passes your connection on through a relay someone shares with everyone on Uplink first. It never sees your address or what you say; the first relay sees your address, but not where it ends up. Slower, and it stops working while no shared relay is there.'),
                control: GlacierSwitch(checked: _tunnel.twoHops, ariaLabel: 'Two hops'.t, onCheckedChange: _tunnel.setTwoHops),
              ),
            if (showField)
              SettingRow(
                key: const ValueKey('tunnel-hop-use'),
                icon: _starting == TunnelWay.hop ? const GhostSpinner(size: 18) : const AppIcon(Lucide.check, size: 18),
                label: _starting == TunnelWay.hop ? 'Checking it answers…'.t : 'Check it and go through it'.t,
                hint: const Tr('Nothing changes unless that relay answers and carries hops to yours.'),
                onPress: _starting != null ? null : () => _choose(TunnelWay.hop, hop: _hop.text),
              ),
            SettingRow(
              key: const ValueKey('tunnel-tor'),
              icon: const AppIcon(Lucide.eyeOff, size: 18),
              label: 'Through Tor',
              hint: Text(torOffered
                  ? 'Everything Uplink connects to goes through the Tor network, so no server learns where you are, and it gets past networks that block messengers. Slower to connect, and it uses more battery.'.t
                  : 'Not in Uplink on this device yet.'.t),
              control: mark(TunnelWay.tor),
              disabled: !torOffered,
              onPress: !torOffered || way == TunnelWay.tor ? null : () => _choose(TunnelWay.tor),
            ),
            if (way == TunnelWay.tor && status != null) SettingRowBox(key: const ValueKey('tunnel-tor-box'), child: said(status, bad: troubled, key: const ValueKey('tunnel-tor-status'))),
            // Said once: where the way chosen says the same as its status above, not again.
            if (_problem != null && _problem != status && _starting == null && !(_typing && showField)) SettingRowBox(child: said(_problem!, bad: true, key: const ValueKey('tunnel-problem'))),
          ],
        );
      },
    );
  }
}
