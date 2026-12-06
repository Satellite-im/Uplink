/// Settings › Host Relay: sharing the relay with everyone on Uplink (lib/relay_host/public_share.dart;
/// docs/CIRCLE_RELAYS.md, section 8). The switch, off by default, beside the circles a relay serves (the wizard's
/// Circles step and the dashboard's Circles), and the share as one more line on the dashboard, like a circle's.
library;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../kit/settings_kit.dart';
import '../l10n/words.dart';
import '../relay_host/hosting.dart';
import '../relay_host/public_share.dart';

/// The switch: shared or not. Kept in limits.json as `"public"`.
Widget publicShareRow(bool on, ValueChanged<bool> onChanged) => SettingRow(
      key: const ValueKey('host-public-share'),
      icon: const AppIcon(Lucide.globe, size: 18),
      label: 'Share with everyone on Uplink',
      hint: const Tr('Uplink\'s relays pass it sealed files and copies for anyone, within the same limits. It never sees anyone\'s address or what they say, and nobody connects to it but Uplink\'s relays, which watch it for a day before they give it anything.'),
      control: GlacierSwitch(checked: on, ariaLabel: 'Share with everyone on Uplink'.t, onCheckedChange: onChanged),
    );

/// How the share stands, in a few words.
String publicShareState(PublicShareView v) => switch (v.state) {
      'public' => 'Sharing'.t,
      'waiting' => v.wait == null ? 'Waiting'.t : 'Waiting · {time} left'.tf({'time': _waitWords(v.wait!)}),
      'full' => 'No room on Uplink\'s relays now'.t,
      _ => 'Not linked yet'.t,
    };

String _waitWords(Duration d) => d.inHours >= 1 ? '{n} h'.tf({'n': d.inHours}) : '{n} min'.tf({'n': d.inMinutes < 1 ? 1 : d.inMinutes});

String _size(int bytes) => bytes >= 1 << 30
    ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
    : bytes >= 1 << 20
    ? '${(bytes / (1 << 20)).toStringAsFixed(1)} MB'
    : '${(bytes / 1024).ceil()} KB';

/// The dashboard's line for the share: how it stands and what it keeps for everyone. Never who: nothing it keeps has a
/// name it can read.
class PublicShareLine extends StatelessWidget {
  const PublicShareLine({super.key, required this.view});
  final PublicShareView view;

  @override
  Widget build(BuildContext context) => SettingRow(
        key: const ValueKey('host-public-line'),
        icon: const AppIcon(Lucide.users, size: 18),
        label: 'Everyone on Uplink',
        hint: Text('{state} · {size} kept for everyone'.tf({'state': publicShareState(view), 'size': _size(view.bytes)})),
      );
}

/// The section for a running relay that can share ([PublicSharing]): the switch, and its line while shared. Nothing for
/// one that can't, or isn't on.
List<Widget> publicShareSections(RelayHosting host) {
  if (host is! PublicSharing || !host.on) return const [];
  final share = host as PublicSharing;
  return [
    PaneSection(
      title: 'Everyone on Uplink',
      description: const Tr('Lend your relay to all of Uplink, not only your circles. Every byte still goes through Uplink\'s own relays first.'),
      children: [
        publicShareRow(share.sharePublic, share.setSharePublic),
        if (share.sharePublic) PublicShareLine(view: share.publicShare),
      ],
    ),
  ];
}
