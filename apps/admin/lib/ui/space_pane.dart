import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/ui/circles/circle_face.dart' show spaceKindIcon, spaceKindTitle;
import 'package:ghost_messaging/ui/hangout_screen.dart' show HangoutChat, RolesScreen;
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart' show VoiceChannel;
import 'package:ghost_messaging/ui/automod_screens.dart' show SpaceAutomodScreen;
import 'package:glacier/glacier.dart';
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:ghost_messaging/art/lucide.g.dart';

import 'admin_kit.dart';
import 'pane_frame.dart';

/// One of the account's own spaces: held open while shown, and looked after with Uplink's own screens.
class SpacePane extends StatefulWidget {
  const SpacePane({super.key, required this.channel});
  final VoiceChannel channel;

  @override
  State<SpacePane> createState() => _SpacePaneState();
}

class _SpacePaneState extends State<SpacePane> {
  HangoutRoom? _room;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    unawaited(_hold());
  }

  Future<void> _hold() async {
    final room = await Voice.instance.hold(widget.channel);
    if (!mounted) {
      if (room != null) unawaited(Voice.instance.release(widget.channel));
      return;
    }
    setState(() {
      _room = room;
      _tried = true;
    });
  }

  @override
  void dispose() {
    if (_room != null) unawaited(Voice.instance.release(widget.channel));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final c = widget.channel;
    if (room == null) return _Waiting(tried: _tried, name: c.name);
    return RoomAdmin(
      room: room,
      icon: spaceKindIcon(c.kind),
      hue: AdminHues.space,
      subtitle: '${spaceKindTitle(c.kind)} · yours',
      rolesAsSettings: true,
      posting: [
        WhoPostsCard(room: room),
        EmbedCard(link: c.link),
      ],
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.tried, required this.name});
  final bool tried;
  final String name;

  @override
  Widget build(BuildContext context) => AdminEmpty(tried ? '$name can\'t be opened until the relay is reached.' : 'Opening $name…', icon: Lucide.wifi);
}

/// A space's room looked after: its people, roles and bans (Uplink's RolesScreen), who may post and anything else
/// given in [posting], and its chat, where messages are deleted and people muted as in Uplink.
class RoomAdmin extends StatefulWidget {
  const RoomAdmin({
    super.key,
    required this.room,
    required this.icon,
    required this.hue,
    required this.subtitle,
    this.rolesAsSettings = false,
    this.posting = const [],
    this.end,
  });
  final HangoutRoom room;
  final LucideIcon icon;
  final Color hue;
  final String subtitle;
  final bool rolesAsSettings;
  final List<Widget> posting;
  final Widget? end;

  @override
  State<RoomAdmin> createState() => _RoomAdminState();
}

class _RoomAdminState extends State<RoomAdmin> {
  String _tab = 'roles';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final room = widget.room;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaneTabs(
          head: ListenableBuilder(
            listenable: room,
            builder: (context, _) => Row(
              children: [
                AdminDisc(widget.icon, widget.hue, size: 36),
                SizedBox(width: t.space(3)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        room.channel.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pageText(t, t.fontSize('lg'), weight: 'bold'),
                      ),
                      Text(
                        '${widget.subtitle} · ${room.roster.banned.length} banned',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
                      ),
                    ],
                  ),
                ),
                if (widget.end != null) ...[SizedBox(width: t.space(2)), widget.end!],
              ],
            ),
          ),
          tabs: const [('roles', 'People & roles'), ('posting', 'Posting'), ('automod', 'Automod'), ('chat', 'Chat')],
          value: _tab,
          onChange: (v) => setState(() => _tab = v),
        ),
        Expanded(
          child: PaneBody(
            child: IndexedStack(
              index: switch (_tab) {
                'posting' => 1,
                'automod' => 2,
                'chat' => 3,
                _ => 0,
              },
              children: [
                PaneNavigator(
                  key: const ValueKey('admin-room-roles'),
                  child: RolesScreen(room: room, settings: widget.rolesAsSettings),
                ),
                ListView(
                  key: const ValueKey('admin-room-posting'),
                  padding: EdgeInsets.all(t.space(3)),
                  children: [
                    for (final w in widget.posting) ...[w, SizedBox(height: t.space(3))],
                  ],
                ),
                // What the automod holds for review here, and its rules (Uplink's own, lib/ui/automod_screens.dart).
                PaneNavigator(key: const ValueKey('admin-room-automod'), child: SpaceAutomodScreen(room: room)),
                PaneNavigator(
                  key: const ValueKey('admin-room-chat'),
                  child: HangoutChat(room: room),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
