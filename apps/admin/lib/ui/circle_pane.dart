import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ghost_messaging/circles/circles.dart';
import 'package:ghost_messaging/kit/settings_type.dart' show pageText;
import 'package:ghost_messaging/ui/circles/circle_face.dart' show CircleFace, spaceKindIcon;
import 'package:ghost_messaging/ui/circles/circle_settings.dart' show CircleSettingsPage;
import 'package:ghost_messaging/ui/hangout_screen.dart' show HangoutChat;
import 'package:ghost_messaging/voice/channels.dart' show Voice;
import 'package:ghost_messaging/voice/hangout.dart';
import 'package:ghost_messaging/voice/voice.dart' show VoiceChannel;
import 'package:ghost_messaging/art/app_icon.dart';
import 'package:glacier/glacier.dart';

import 'admin_kit.dart';
import 'pane_frame.dart';

/// A circle looked after: Uplink's own circle settings (overview, roles, plugins, members with kicks and bans,
/// invites, the welcome, paid entry, spaces), and its spaces' chats, read and kept tidy from here.
class CirclePane extends StatefulWidget {
  const CirclePane({super.key, required this.seed});
  final String seed;

  @override
  State<CirclePane> createState() => _CirclePaneState();
}

class _CirclePaneState extends State<CirclePane> {
  String _tab = 'settings';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: Circles.instance,
      builder: (context, _) {
        final c = Circles.instance.bySeed(widget.seed);
        if (c == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PaneTabs(
              head: Row(
                children: [
                  CircleFace.of(c, size: 36, ringed: false),
                  SizedBox(width: t.space(3)),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: pageText(t, t.fontSize('lg'), weight: 'bold'),
                        ),
                        Text(
                          '${c.spaces.length} ${c.spaces.length == 1 ? 'space' : 'spaces'} · ${Circles.instance.onlineIn(c)} here · ${c.manifest.removed.length} banned',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3')),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              tabs: const [('settings', 'Settings'), ('chats', 'Chats')],
              value: _tab,
              onChange: (v) => setState(() => _tab = v),
            ),
            Expanded(
              child: PaneBody(
                child: IndexedStack(
                  index: _tab == 'chats' ? 1 : 0,
                  children: [
                    PaneNavigator(
                      key: ValueKey('admin-circle-settings-${c.seed}'),
                      child: CircleSettingsPage(seed: c.seed, embedded: true),
                    ),
                    _CircleChats(key: ValueKey('admin-circle-chats-${c.seed}'), circle: c),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A circle's spaces down the side and the chosen one's chat beside them.
class _CircleChats extends StatefulWidget {
  const _CircleChats({super.key, required this.circle});
  final Circle circle;

  @override
  State<_CircleChats> createState() => _CircleChatsState();
}

class _CircleChatsState extends State<_CircleChats> {
  String? _seed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final spaces = [
      for (final ch in widget.circle.channels)
        if (ch.hangout) ch,
    ];
    final chosen = spaces.where((s) => s.seed == _seed).firstOrNull ?? spaces.firstOrNull;
    if (chosen == null) return const AdminEmpty('This circle has no spaces with a chat yet.');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 220,
          color: t.color('glacier-surface-sunken'),
          child: ListView(
            padding: EdgeInsets.all(t.space(2)),
            children: [
              for (final s in spaces)
                GlacierPressable(
                  key: ValueKey('admin-circle-space-${s.seed}'),
                  onPressed: () => setState(() => _seed = s.seed),
                  semanticLabel: s.name,
                  builder: (context, state) => Container(
                    margin: EdgeInsets.only(bottom: t.space(1)),
                    padding: EdgeInsets.symmetric(horizontal: t.space(2), vertical: t.space(2)),
                    decoration: BoxDecoration(
                      color: s == chosen ? AdminHues.circle.withValues(alpha: 0.12) : (state.hovered ? t.color('glacier-hover') : null),
                      border: BorderDirectional(start: BorderSide(color: s == chosen ? AdminHues.circle : const Color(0x00000000), width: 2)),
                    ),
                    child: Row(
                      children: [
                        AppIcon(spaceKindIcon(s.kind), size: 16, color: s == chosen ? AdminHues.circle : t.color('app-ink-3')),
                        SizedBox(width: t.space(2)),
                        Expanded(
                          child: Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: pageText(t, t.fontSize('sm'), weight: s == chosen ? 'semibold' : 'medium'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        Container(width: t.len('glacier-hairline'), color: t.color('glacier-border-subtle')),
        Expanded(
          child: _HeldChat(key: ValueKey('admin-held-${chosen.seed}'), channel: chosen),
        ),
      ],
    );
  }
}

/// [channel]'s chat, held open while shown.
class _HeldChat extends StatefulWidget {
  const _HeldChat({super.key, required this.channel});
  final VoiceChannel channel;

  @override
  State<_HeldChat> createState() => _HeldChatState();
}

class _HeldChatState extends State<_HeldChat> {
  HangoutRoom? _room;

  @override
  void initState() {
    super.initState();
    unawaited(
      Voice.instance.hold(widget.channel).then((r) {
        if (!mounted) {
          if (r != null) unawaited(Voice.instance.release(widget.channel));
          return;
        }
        setState(() => _room = r);
      }),
    );
  }

  @override
  void dispose() {
    if (_room != null) unawaited(Voice.instance.release(widget.channel));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    if (room == null) return AdminEmpty('Opening ${widget.channel.name}…');
    return PaneNavigator(child: HangoutChat(room: room));
  }
}
