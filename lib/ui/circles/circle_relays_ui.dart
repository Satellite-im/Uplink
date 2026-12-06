/// Circle relays in the circle's members list (docs/CIRCLE_RELAYS.md, section 3; lib/circles/circle_relays.dart): the
/// owner or an admin sees each offer waiting, "Ana offered a circle relay: 20 GB, up to 5 MB/s", with Accept and
/// Decline, quiet above the list as a moved admin's ask is; everyone sees which relays serve the circle, under their
/// own heading below the people, each named by its host and never by an address. The host, the owner or an admin
/// presses one to withdraw it.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../../art/app_icon.dart';
import '../../art/lucide.g.dart';
import '../../circles/circles.dart';
import '../../kit/settings_type.dart';
import '../../l10n/words.dart';
import '../common.dart' show Choice, showChoices, toast;
import '../drawer_head.dart';
import 'new_circle.dart' show circlePeople;

/// "20 GB, up to 5 MB/s": what a relay offers, in words. The faster of up and down is said; with neither capped, the
/// disk alone.
String relayLimitsLine(int disk, int up, int down) {
  final rate = math.max(up, down);
  final size = relaySize(disk);
  return rate == 0 ? size : '{size}, up to {rate}/s'.tf({'size': size, 'rate': relaySize(rate)});
}

/// A size in whole units where it is one ("20 GB", "5 MB"), else to one place ("1.5 GB").
String relaySize(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1000 && i < units.length - 1) {
    v /= 1000;
    i++;
  }
  final whole = (v - v.roundToDouble()).abs() < 0.05;
  return '${whole ? v.round() : v.toStringAsFixed(1)} ${units[i]}';
}

/// The name of [id] in [c], as the members list has it: "You" for this device's person, "Someone" where unknown.
String _hostName(Circle c, String id) {
  final p = circlePeople(c).where((p) => p.id == id).firstOrNull;
  if (p == null || p.name.isEmpty) return 'Someone'.t;
  return p.me ? 'You'.t : ownWords(p.name);
}

/// What sits above [c]'s members: the offers waiting for its owner or an admin. Empty for anyone else.
List<Widget> circleRelayOffers(Circle c) {
  final relays = Circles.instance.relays;
  if (!relays.mayGrant(c)) return const [];
  return [for (final o in relays.waiting(c)) CircleRelayOfferCard(key: ValueKey('circle-relay-offer-${o.relay}'), circle: c, offer: o)];
}

/// What sits below [c]'s members: the relays serving it, under their heading. Empty where there are none.
List<Widget> circleRelayRows(BuildContext context, Circle c) {
  final t = context.tokens;
  final live = Circles.instance.relaysOf(c);
  if (live.isEmpty) return const [];
  return [
    Padding(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(2), t.space(2), 0),
      child: DrawerHeading('Circle relays — {count}'.tf({'count': '${live.length}'})),
    ),
    for (final r in live) CircleRelayRow(key: ValueKey('circle-relay-${r.relay}'), circle: c, relay: r),
    SizedBox(height: t.space(3)),
  ];
}

/// An offer waiting for the owner or an admin: who offered what, Accept and Decline.
class CircleRelayOfferCard extends StatelessWidget {
  const CircleRelayOfferCard({super.key, required this.circle, required this.offer});
  final Circle circle;
  final CircleRelayOffer offer;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final relays = Circles.instance.relays;
    Widget action(String key, String words, Future<bool> Function() run, {bool strong = false}) => GlacierPressable(
          key: ValueKey(key),
          onPressed: () => unawaited(run()),
          semanticLabel: words,
          builder: (context, state) => Padding(
            padding: EdgeInsetsDirectional.fromSTEB(0, t.space(1), t.space(4), t.space(1)),
            child: Text(words, style: pageText(t, t.fontSize('sm'), weight: strong ? 'bold' : 'regular', color: t.color(state.pressed ? 'app-ink-3' : (strong ? 'app-ink' : 'app-ink-2')))),
          ),
        );
    final line = '{host} offered a circle relay: {limits}'.tf({'host': _hostName(circle, offer.by), 'limits': relayLimitsLine(offer.disk, offer.up, offer.down)});
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(1), t.space(2), t.space(3)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: EdgeInsetsDirectional.only(top: 2, end: t.space(2)), child: AppIcon(Lucide.hardDrive, size: 16, color: t.color('app-ink-2'))),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(line, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
            SizedBox(height: t.space(1)),
            Wrap(children: [
              action('circle-relay-accept', 'Accept'.t, () => relays.accept(circle, offer.relay), strong: true),
              action('circle-relay-decline', 'Decline'.t, () => relays.decline(circle, offer.relay)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// A relay serving the circle: its host's relay, what it gives, and (for its host, the owner or an admin) a press to
/// withdraw it.
class CircleRelayRow extends StatelessWidget {
  const CircleRelayRow({super.key, required this.circle, required this.relay});
  final Circle circle;
  final CircleRelay relay;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final circles = Circles.instance;
    final me = circles.signer?.id;
    final mine = me != null && me == relay.host;
    final may = mine || circles.relays.mayGrant(circle);
    final name = relay.host.isEmpty ? 'A member\'s relay'.t : (mine ? 'Your relay'.t : '{host}\'s relay'.tf({'host': _hostName(circle, relay.host)}));
    void menu() => showChoices(context, title: name, choices: [
          Choice('Withdraw relay', Lucide.unlink, () async {
            final ok = await circles.relays.withdraw(circle, relay.relay);
            if (context.mounted && ok) toast(context, 'Relay withdrawn');
          }, danger: true),
        ]);
    return GlacierPressable(
      onPressed: may ? menu : null,
      semanticLabel: '$name, ${relayLimitsLine(relay.disk, relay.up, relay.down)}',
      builder: (context, s) => Container(
        decoration: BoxDecoration(color: s.pressed || s.hovered ? t.color('app-paper-3') : null, borderRadius: BorderRadius.circular(t.radius('sm'))),
        padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(2), t.space(2), t.space(2)),
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: t.color('app-paper-3')),
            child: AppIcon(Lucide.hardDrive, size: 16, color: t.color('app-ink-2')),
          ),
          SizedBox(width: t.space(3)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('md'), weight: 'medium')),
              Text(relayLimitsLine(relay.disk, relay.up, relay.down), maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
            ]),
          ),
        ]),
      ),
    );
  }
}
