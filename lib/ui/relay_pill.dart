/// The relay pill on the Mac's title strip (Matt, 2026-12-05: "add a status pill to the titlebar that we can hover to
/// see all the offical relay status with pings and pick which relay we want to use"): a dot in the colour of how the
/// relay in use stands, its city and how far it is. Hovered or pressed, a card lists every official relay
/// (lib/net/official_relays.dart) with its ping, the one in use marked; pressing another moves this account to it, as
/// Settings › Routes › Relay server does (Net.useRelay, asked first with what moving means).
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/semantic_colors.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/added_relays.dart';
import '../net/net.dart';
import '../net/official_relays.dart';
import '../net/relay_choice.dart' show relayInUseWords, tidyRelayAddress;
import 'common.dart';
import 'added_relays_section.dart' show useAddedRelay;
import 'relay_host_section.dart' show decideRelay;

/// How a ping reads: "42 ms", or a dash where the relay didn't answer.
String pingWords(RelayStatus? s) => s == null ? '…' : (!s.up ? 'Down'.t : (s.ms == null ? '' : '{ms} ms'.tf({'ms': s.ms})));

/// An added relay's answer as an official one's (lib/net/added_relays.dart), for [pingWords] and [relayHue].
RelayStatus? addedStatus(AddedRelayStatus? a) => a == null ? null : RelayStatus(up: a.up, ms: a.ms, at: a.at);

/// The colour of how a relay stands: online answering quickly, warning slow or not asked yet, danger down.
Color relayHue(Tokens t, RelayStatus? s) {
  if (s == null) return t.color('app-ink-3');
  if (!s.up) return t.danger;
  return (s.ms ?? 0) > 400 ? t.warn : t.online;
}

/// One of Uplink's official relays by its city, in the language drawn now ([relayInUseWords]' own, which lib/net keeps
/// in English).
String officialRelayWords(OfficialRelay r) => r.home ? relayInUseWords(Net.defaultHub) : 'Uplink\'s relay in {city}'.tf({'city': r.city});

/// Moves to [relay] where the person says yes, and says how that went.
Future<void> pickRelay(BuildContext context, OfficialRelay relay, {Net? net}) async {
  final n = net ?? Net.instance;
  if (relay.isAt(n.hubUrl)) return;
  final r = await n.useRelay(relay.home ? '' : relay.hub, decide: (url, check) => decideRelay(context, url, check));
  if (!context.mounted || r.declined) return;
  toast(context, r.problem ?? 'Using {relay}'.tf({'relay': officialRelayWords(relay)}), tone: r.problem == null ? GlacierToastTone.neutral : GlacierToastTone.danger);
}

class RelayPill extends StatefulWidget {
  const RelayPill({super.key, this.side = 28, required this.under, this.relays, this.added, this.net});
  final double side;

  /// The context under the strip, for the sheet and the toasts: the strip stands above the app's navigator.
  final BuildContext? Function() under;

  /// The app's own unless a test gives them.
  final OfficialRelays? relays;

  /// The relays added by hand (Settings › Routes › Relay server › Your relays), listed under Uplink's.
  final AddedRelays? added;
  final Net? net;

  @override
  State<RelayPill> createState() => _RelayPillState();
}

class _RelayPillState extends State<RelayPill> {
  final _portal = OverlayPortalController(debugLabel: 'relay card');
  final _link = LayerLink();
  Timer? _closing;
  Timer? _opening;

  OfficialRelays get _relays => widget.relays ?? OfficialRelays.instance;
  AddedRelays get _added => widget.added ?? AddedRelays.instance;
  Net get _net => widget.net ?? Net.instance;

  @override
  void dispose() {
    _closing?.cancel();
    _opening?.cancel();
    super.dispose();
  }

  void _open({bool now = false}) {
    _closing?.cancel();
    if (_portal.isShowing) return;
    _opening?.cancel();
    _opening = Timer(now ? Duration.zero : const Duration(milliseconds: 250), () {
      if (mounted && Overlay.maybeOf(context) != null) setState(_portal.show);
    });
  }

  void _close() {
    _opening?.cancel();
    _closing?.cancel();
    _closing = Timer(const Duration(milliseconds: 200), () {
      if (mounted && _portal.isShowing) setState(_portal.hide);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([_relays, _added, _net]),
      builder: (context, _) {
        final hub = _net.hubUrl;
        final here = officialRelayAt(hub);
        // A relay added by hand is timed as the official ones are, while the pill is shown.
        final added = here == null ? _added.urls.where((u) => u == hub || u == tidyRelayAddress(hub)).firstOrNull : null;
        final status = here != null ? _relays.statusOf(here) : (added != null ? addedStatus(_added.statusOf(added)) : null);
        final hue = here == null && added == null ? t.color('app-ink-3') : relayHue(t, status);
        final name = here?.city ?? (Uri.tryParse(hub)?.host ?? hub);
        final ping = here == null && added == null ? '' : pingWords(status);
        final label = ping.isEmpty ? name : '$name · $ping';
        return MouseRegion(
          onEnter: (_) => _open(),
          onExit: (_) => _close(),
          child: OverlayPortal(
            controller: _portal,
            overlayChildBuilder: (context) => PositionedDirectional(
              start: 0,
              top: 0,
              child: CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                targetAnchor: AlignmentDirectional.bottomEnd.resolve(Directionality.of(context)),
                followerAnchor: AlignmentDirectional.topEnd.resolve(Directionality.of(context)),
                offset: Offset(0, t.space(1)),
                child: MouseRegion(
                  onEnter: (_) => _open(now: true),
                  onExit: (_) => _close(),
                  child: RelayCard(
                    relays: _relays,
                    added: _added,
                    hubUrl: hub,
                    onPick: (r) {
                      setState(_portal.hide);
                      final c = widget.under() ?? context;
                      unawaited(pickRelay(c, r, net: _net));
                    },
                    onPickAdded: (url) {
                      setState(_portal.hide);
                      final c = widget.under() ?? context;
                      unawaited(useAddedRelay(c, url, net: _net));
                    },
                  ),
                ),
              ),
            ),
            child: CompositedTransformTarget(
              link: _link,
              child: GlacierPressable(
                key: const ValueKey('relay-pill'),
                semanticLabel: 'Relay: {relay}'.tf({'relay': label}),
                onPressed: () => _portal.isShowing ? setState(_portal.hide) : _open(now: true),
                builder: (context, press) => GlacierFocusRing(
                  visible: press.focused,
                  radius: t.radius('full'),
                  child: Container(
                    height: widget.side,
                    padding: EdgeInsets.symmetric(horizontal: t.space(3)),
                    decoration: BoxDecoration(
                      color: t.color(press.pressed ? 'app-paper-3' : 'app-paper-2'),
                      borderRadius: BorderRadius.circular(widget.side / 2),
                      border: Border.all(color: status != null && !status.up ? hue.withValues(alpha: 0.6) : t.color('app-rule')),
                    ),
                    alignment: Alignment.center,
                    child: ExcludeSemantics(
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(key: const ValueKey('relay-pill-dot'), width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: hue)),
                        SizedBox(width: t.space(2)),
                        Text(label, key: const ValueKey('relay-pill-label'), maxLines: 1, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: t.color('app-ink-2'))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The card under the pill: every official relay with its ping, then those added by hand, the one in use marked, each
/// pressed to move to it.
class RelayCard extends StatelessWidget {
  const RelayCard({super.key, required this.relays, this.added, required this.hubUrl, required this.onPick, this.onPickAdded});
  final OfficialRelays relays;
  final AddedRelays? added;
  final String hubUrl;
  final void Function(OfficialRelay relay) onPick;
  final void Function(String url)? onPickAdded;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([relays, ?added]),
      builder: (context, _) => Container(
        key: const ValueKey('relay-card'),
        width: 280,
        padding: EdgeInsets.symmetric(vertical: t.space(2)),
        decoration: BoxDecoration(
          color: t.color('app-paper'),
          borderRadius: BorderRadius.circular(t.radius('lg')),
          border: Border.all(color: t.color('app-rule')),
          boxShadow: [BoxShadow(color: const Color(0x33000000), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(1), t.space(3), t.space(2)),
            child: Text('Uplink\'s relays'.t, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-3'))),
          ),
          for (final r in officialRelays) _row(context, r),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(2), t.space(3), t.space(1)),
            child: Text('They pass messages to each other, so friends on any of them reach you.'.t, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'), height: 1.35)),
          ),
          if (added != null && added!.urls.isNotEmpty) ...[
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(3), t.space(3), t.space(2)),
              child: Text('Your relays'.t, style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-3'))),
            ),
            for (final url in added!.urls) _addedRow(context, url),
          ],
        ]),
      ),
    );
  }

  Widget _addedRow(BuildContext context, String url) {
    final t = context.tokens;
    final s = addedStatus(added!.statusOf(url));
    final inUse = url == hubUrl || url == tidyRelayAddress(hubUrl);
    final host = AddedRelays.hostOf(url);
    return GlacierPressable(
      key: ValueKey('relay-row-added-$url'),
      semanticLabel: '$host, ${pingWords(s)}${inUse ? ', ${'in use'.t}' : ''}',
      onPressed: inUse || onPickAdded == null ? null : () => onPickAdded!(url),
      builder: (context, press) => Container(
        color: press.hovered || press.pressed ? t.color('app-paper-2') : null,
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 2),
        child: ExcludeSemantics(
          child: Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: relayHue(t, s))),
            SizedBox(width: t.space(2)),
            Expanded(child: Text(host, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: inUse ? 'semibold' : 'regular', color: t.color('app-ink')))),
            Text(pingWords(s), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
            SizedBox(width: t.space(2)),
            SizedBox(width: 16, child: inUse ? AppIcon(Lucide.check, size: 15, color: t.online) : null),
          ]),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, OfficialRelay r) {
    final t = context.tokens;
    final s = relays.statusOf(r);
    final inUse = r.isAt(hubUrl);
    return GlacierPressable(
      key: ValueKey('relay-row-${r.code}'),
      semanticLabel: '${r.city}, ${pingWords(s)}${inUse ? ', ${'in use'.t}' : ''}',
      onPressed: inUse ? null : () => onPick(r),
      builder: (context, press) => Container(
        color: press.hovered || press.pressed ? t.color('app-paper-2') : null,
        padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 2),
        child: ExcludeSemantics(
          child: Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: relayHue(t, s))),
            SizedBox(width: t.space(2)),
            Expanded(child: Text(r.city, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: inUse ? 'semibold' : 'regular', color: t.color('app-ink')))),
            Text(pingWords(s), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
            SizedBox(width: t.space(2)),
            SizedBox(width: 16, child: inUse ? AppIcon(Lucide.check, size: 15, color: t.online) : null),
          ]),
        ),
      ),
    );
  }
}
