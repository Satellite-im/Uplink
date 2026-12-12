import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/me/me.dart';
import 'package:ghost_messaging/net/carrier.dart' show CarrierState;
import 'package:ghost_messaging/net/net.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';
import 'package:ghost_messaging/ui/account_screens.dart' show askSignOut;
import 'package:ghost_messaging/ui/common.dart' show IconTap;
import 'package:ghost_messaging/ui/circles/circle_face.dart' show CircleFace, spaceKindIcon;
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/voice.dart' show VoiceChannel;
import 'package:glacier/glacier.dart';

import '../admin_model.dart';
import '../sdk_spaces.dart';
import 'admin_kit.dart';
import 'blueprint.dart';
import 'circle_pane.dart';
import 'overview_pane.dart';
import 'people_pane.dart';
import 'sdk_pane.dart';
import 'space_pane.dart';

/// What the admin home shows: one of its places, a circle, one of the account's own spaces, or a space made with the
/// SDK (by its id in [SdkSpaces]).
enum AdminKind { overview, people, circle, space, sdk, addSdk }

typedef AdminPlace = ({AdminKind kind, String id});

const AdminPlace overviewPlace = (kind: AdminKind.overview, id: '');

/// The admin home: a sidebar of places, circles and spaces, in the wallet page's look (lib/ui/wallet/wallet_home.dart),
/// and what is chosen beside it, drawn by Uplink's own screens where Uplink has them.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => AdminHomeState();
}

class AdminHomeState extends State<AdminHome> {
  AdminPlace _place = overviewPlace;

  AdminPlace get place => _place;

  void choose(AdminPlace p) {
    if (p != _place) setState(() => _place = p);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Listenable.merge([Circles.instance, Voice.instance, SdkSpaces.instance, Me.instance, Net.instance]),
      builder: (context, _) {
        final circles = managedCircles();
        final spaces = ownSpaces();
        // What was chosen and has gone (a circle left, a space deleted): the overview again.
        var p = _place;
        if ((p.kind == AdminKind.circle && !circles.any((c) => c.seed == p.id)) ||
            (p.kind == AdminKind.space && !spaces.any((s) => s.seed == p.id)) ||
            (p.kind == AdminKind.sdk && SdkSpaces.instance.byId(p.id) == null)) {
          p = overviewPlace;
        }
        return BlueprintGround(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 236, child: _Sidebar(place: p, circles: circles, spaces: spaces, onChoose: choose)),
            Container(width: t.len('glacier-hairline'), color: t.color('glacier-border')),
            Expanded(child: KeyedSubtree(key: ValueKey('admin-${p.kind.name}-${p.id}'), child: _pane(p, circles, spaces))),
          ]),
        );
      },
    );
  }

  Widget _pane(AdminPlace p, List<Circle> circles, List<VoiceChannel> spaces) => switch (p.kind) {
        AdminKind.overview => OverviewPane(circles: circles, spaces: spaces, onChoose: choose),
        AdminKind.people => PeoplePane(circles: circles),
        AdminKind.circle => CirclePane(seed: p.id),
        AdminKind.space => SpacePane(channel: spaces.firstWhere((s) => s.seed == p.id)),
        AdminKind.sdk => SdkPane(entry: SdkSpaces.instance.byId(p.id)!, onGone: () => choose(overviewPlace)),
        AdminKind.addSdk => AddSdkPane(onAdded: (id) => choose((kind: AdminKind.sdk, id: id))),
      };
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.place, required this.circles, required this.spaces, required this.onChoose});
  final AdminPlace place;
  final List<Circle> circles;
  final List<VoiceChannel> spaces;
  final ValueChanged<AdminPlace> onChoose;

  @override
  Widget build(BuildContext context) => GlacierScope(
        classes: const {'app-side'},
        child: Builder(builder: (context) {
          final t = context.tokens;
          final sdk = SdkSpaces.instance.all;
          return ColoredBox(
            key: const ValueKey('admin-side'),
            color: t.color('glacier-surface-sunken'),
            child: ListView(
              padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(3), t.space(2), t.space(4)),
              children: [
                const _AccountCard(),
                SizedBox(height: t.space(2)),
                _row(context, overviewPlace, label: 'Overview', lead: const AdminDisc(Lucide.layoutGrid, AdminHues.overview, size: 22, iconSize: 13), hue: AdminHues.overview),
                _row(context, (kind: AdminKind.people, id: ''), label: 'People', lead: const AdminDisc(Lucide.users, AdminHues.people, size: 22, iconSize: 13), hue: AdminHues.people),
                _heading(t, 'Circles'),
                if (circles.isEmpty) _empty(t, 'No circle you own or help run.'),
                for (final c in circles)
                  _row(
                    context,
                    (kind: AdminKind.circle, id: c.seed),
                    label: c.name,
                    lead: CircleFace.of(c, size: 22, ringed: false),
                    hue: AdminHues.circle,
                    count: Circles.instance.onlineIn(c),
                  ),
                _heading(t, 'Spaces'),
                for (final s in spaces) _row(context, (kind: AdminKind.space, id: s.seed), label: s.name, lead: AdminDisc(spaceKindIcon(s.kind), AdminHues.space, size: 22, iconSize: 13), hue: AdminHues.space),
                for (final e in sdk) _row(context, (kind: AdminKind.sdk, id: e.id), label: e.space.name, lead: const AdminDisc(Lucide.code, AdminHues.sdk, size: 22, iconSize: 13), hue: AdminHues.sdk, tag: 'SDK'),
                _row(context, (kind: AdminKind.addSdk, id: ''), label: 'Add a space by its link', lead: BlueprintDashed(child: SizedBox(width: 22, height: 22, child: Center(child: AppIcon(Lucide.plus, size: 12, color: t.color('app-ink-3'))))), hue: AdminHues.sdk),
              ],
            ),
          );
        }),
      );

  Widget _heading(Tokens t, String words) => Padding(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(4), t.space(2), t.space(1)),
        child: Text(words.toUpperCase(), style: adminCaption(t)),
      );

  Widget _empty(Tokens t, String words) => Padding(
        padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(1), t.space(2), t.space(1)),
        child: Text(words, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
      );

  Widget _row(BuildContext context, AdminPlace p, {required String label, required Widget lead, required Color hue, int? count, String? tag}) {
    final t = context.tokens;
    final shown = p == place;
    return Padding(
      padding: const EdgeInsets.only(top: 1),
      child: GlacierPressable(
        key: ValueKey('admin-place-${p.kind.name}${p.id.isEmpty ? '' : '-${p.id}'}'),
        onPressed: () => onChoose(p),
        semanticLabel: label,
        builder: (context, state) => GlacierFocusRing(
          visible: state.focused,
          radius: 0,
          child: Container(
            padding: EdgeInsetsDirectional.fromSTEB(t.space(2), t.space(1) + 1, t.space(2), t.space(1) + 1),
            decoration: BoxDecoration(
              color: shown ? Ink.accent.withValues(alpha: 0.1) : (state.pressed ? t.color('glacier-active') : (state.hovered ? t.color('glacier-hover') : null)),
              border: BorderDirectional(start: BorderSide(color: shown ? Ink.accent : const Color(0x00000000), width: 2)),
            ),
            child: Row(children: [
              lead,
              SizedBox(width: t.space(2)),
              Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: shown ? 'semibold' : 'medium', color: t.color(shown ? 'app-ink' : 'app-ink-2')))),
              if (tag != null) AdminChip(tag, hue: AdminHues.sdk),
              if (count != null && count > 0)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 6, height: 6, color: AdminHues.online),
                  SizedBox(width: t.space(1)),
                  Directionality(textDirection: TextDirection.ltr, child: Text('$count', style: pageText(t, t.fontSize('xs'), weight: 'semibold', color: t.color('app-ink-3')))),
                ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Whose account this is, and whether the relay is reached.
class _AccountCard extends StatelessWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hub = Net.instance.hub;
    return ValueListenableBuilder<CarrierState>(
      valueListenable: hub?.state ?? ValueNotifier(CarrierState.down),
      builder: (context, state, _) {
        final up = state == CarrierState.up;
        return AdminCard(
          padding: EdgeInsets.all(t.space(2) + 2),
          child: Row(children: [
            const AdminDisc(Lucide.shieldCheck, Ink.accent, size: 30),
            SizedBox(width: t.space(2) + 2),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('@${Me.instance.username ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), weight: 'bold')),
                Text('UPLINK ADMIN', maxLines: 1, overflow: TextOverflow.ellipsis, style: adminCaption(t)),
              ]),
            ),
            Tooltipish(
              words: up ? 'Connected to the relay' : 'Not connected',
              child: Container(width: 7, height: 7, color: up ? AdminHues.online : t.color('app-ink-3')),
            ),
            SizedBox(width: t.space(1)),
            // Signing out as Uplink does (account_screens.dart askSignOut): in a browser, everything of the account
            // kept there deleted.
            IconTap(key: const ValueKey('admin-sign-out'), icon: Lucide.logOut, label: 'Sign out', onPressed: () => askSignOut(context)),
          ]),
        );
      },
    );
  }
}

/// [child] with [words] read out for it, where a pointer can't hover for a tip.
class Tooltipish extends StatelessWidget {
  const Tooltipish({super.key, required this.words, required this.child});
  final String words;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(label: words, child: child);
}
