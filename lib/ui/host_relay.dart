import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../circles/circles.dart' hide roomHashOf;
import '../circles/relay_offers.dart';
import '../kit/settings_kit.dart';
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../net/net.dart';
import '../platform_info.dart';
import '../relay_host/hosting.dart';
import '../relay_host/limits.dart';
import '../relay_host/relay_stats.dart';
import '../relay_host/words.dart';
import 'circles/new_circle.dart' show circlePeople;
import 'nav_bar.dart' show HoverTip;
import 'common.dart';
import 'relay_host_section.dart';
import 'remote_relay_ui.dart';
import 'uplink_relay_section.dart';

/// Settings › Host Relay (docs/CIRCLE_RELAYS.md, section 1; Matt, 2026-12-06: "a new section in the settings called
/// "Host Relay" for this with a good UI to follow all traffic configure circles etc"): in place of Settings › Routes ›
/// Host a relay on this device, on the Mac, Windows, Linux and Android (never an iPhone or a browser, which make no
/// relay host). It opens on the wizard until the relay is set up ([HostRelayWizard]), and on the dashboard after
/// ([HostRelayDashboard]). Neither ever shows a member's name or address: a circle's share, never a person's.
List<Widget> hostRelayPage(BuildContext context, Object? _) {
  final host = Net.instance.relayHost;
  if (host == null) return const [];
  return [HostRelayPane(host: host), if (UplinkRelaySection.shownFor(host)) UplinkRelaySection(host: host), const RemoteRelaysSection()];
}

/// Settings' line under Host Relay: off, not set up, or how it stands.
String hostRelaySummary(RelayHosting? host) {
  if (host == null) return '';
  if (!host.setUp) return 'Not set up'.t;
  if (!host.on) return 'Paused'.t;
  final n = host.circlesChosen.length;
  return host.state == HostState.up ? (n == 0 ? 'Running'.t : 'Running · {n} circles'.tf({'n': n})) : hostStateWords(host).t;
}

/// The circles this device is in, as the wizard and the dashboard list them.
List<HostCircle> hostCirclesNow() => [
      for (final c in Circles.instance.all)
        () {
          final people = circlePeople(c);
          final owner = people.where((p) => p.owner).firstOrNull;
          return HostCircle(
            room: roomHashOf(c.room),
            name: c.name,
            members: people.length,
            owner: owner?.name ?? '',
            mine: owner?.me ?? c.mine,
            rooms: {roomHashOf(c.room), for (final ch in c.channels) ...[roomHashOf(ch.room), roomHashOf(ch.chatRoom)]},
          );
        }(),
    ];

/// The page: the wizard or the dashboard, once its limits are read.
class HostRelayPane extends StatefulWidget {
  const HostRelayPane({super.key, required this.host, this.circles = hostCirclesNow, this.now, this.offers});
  final ManagedRelay host;

  /// What puts the host's choice of circles into the circles; the app's own unless a test gives one.
  final RelayOffers? offers;

  /// The circles listed; the device's own unless a test gives others.
  final List<HostCircle> Function() circles;

  /// The clock the dashboard's times are told by (a test's own).
  final DateTime Function()? now;

  @override
  State<HostRelayPane> createState() => _HostRelayPaneState();
}

class _HostRelayPaneState extends State<HostRelayPane> {
  bool _read = false, _again = false;

  @override
  void initState() {
    super.initState();
    unawaited(widget.host.loadLimits().then((_) {
      if (mounted) setState(() => _read = true);
    }, onError: (Object _) {
      if (mounted) setState(() => _read = true);
    }));
  }

  @override
  Widget build(BuildContext context) {
    if (!_read) return const SizedBox.shrink();
    final offers = widget.offers ?? RelayOffers.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.host, offers.circles.relays]),
      builder: (context, _) {
        final host = widget.host;
        final circles = widget.circles();
        // Which rooms are each chosen circle's, so the relay keeps their data under its share: only members know.
        host.circleRooms({for (final c in circles) if (host.circlesChosen.contains(c.room)) c.room: c.rooms});
        if (host is SharedWithUplinkRelay && (host as SharedWithUplinkRelay).mayHandOver) (host as SharedWithUplinkRelay).noteCircles(circles);
        // The choice put into the circles themselves: an offer for each turned on, withdrawn for each turned off. After
        // this frame, as it may say something in a circle's room.
        if (host.setUp) Future.microtask(() => offers.sync(host)).ignore();
        if (!host.setUp || _again) {
          return HostRelayWizard(
            key: const ValueKey('host-wizard'),
            host: host,
            circles: circles,
            start: host.limits,
            onDone: () => setState(() => _again = false),
            onCancel: _again ? () => setState(() => _again = false) : null,
          );
        }
        return HostRelayDashboard(key: const ValueKey('host-dashboard'), host: host, circles: circles, now: widget.now, stateOf: (room) => offers.stateOf(host, room), onSetUpAgain: () => setState(() => _again = true));
      },
    );
  }
}

// --- sizes, rates and what they hold -------------------------------------------------------------------------------

const _kb = 1000, _mb = 1000 * 1000, _gb = 1000 * 1000 * 1000;

/// A size in words, as the app shows sizes (decimal): "820 B", "14 KB", "2.1 MB", "40 GB", "1.2 TB".
String sizeWords(int bytes) {
  if (bytes < _kb) return '$bytes B';
  if (bytes < _mb) return '${(bytes / _kb).round()} KB';
  if (bytes < _gb) {
    final mb = bytes / _mb;
    return '${mb < 10 ? mb.toStringAsFixed(1) : mb.round()} MB';
  }
  final gb = bytes / _gb;
  if (gb < 1000) return '${gb < 10 ? gb.toStringAsFixed(1) : gb.round()} GB';
  return '${(gb / 1000).toStringAsFixed(1)} TB';
}

/// A rate in words: "5 MB/s".
String rateWords(int bytesASecond) => '${sizeWords(bytesASecond)}/s';

/// What [l]'s disk holds, roughly: a month of a circle's history is taken as 500 MB.
String holdsWords(HostLimits l) {
  final circles = math.max(1, l.historyBytes ~/ (500 * _mb));
  return 'About a month of history for {n} circles, and {files} of their files.'.tf({'n': circles, 'files': sizeWords(l.filesBytes)});
}

/// What [l]'s rates carry, roughly: a member chatting is taken as 25 KB a second, and a 1 GB file as going at the
/// lesser of the two rates.
String carriesWords(HostLimits l) {
  final rates = [l.up, l.down].where((r) => r > 0);
  if (rates.isEmpty) return 'As much as your connection carries.'.t;
  final least = rates.reduce(math.min);
  final members = math.max(1, least ~/ (25 * _kb));
  final secs = (_gb / least).ceil();
  final time = secs < 90 ? '{n} seconds'.tf({'n': secs}) : (secs < 5400 ? '{n} minutes'.tf({'n': (secs / 60).round()}) : '{n} hours'.tf({'n': (secs / 3600).round()}));
  return 'About {members} members chatting, or one 1 GB file in {time}.'.tf({'members': members, 'time': time});
}

/// The rates offered for upload and download, in bytes a second (0: unlimited).
const rateChoices = [0, 1 * _mb, 5 * _mb, 10 * _mb, 25 * _mb];

/// The monthly totals offered (0: no cap).
const monthChoices = [0, 100 * _gb, 500 * _gb, 1000 * _gb, 2000 * _gb];

String _rateChoice(int r) => r == 0 ? 'Unlimited'.t : rateWords(r);
String _monthChoice(int m) => m == 0 ? 'No cap'.t : sizeWords(m);

/// The disk steps the slider offers on a drive with [most] to give: whole GB from 1, by 1 to 10, by 5 to 50, by 10 to
/// 200, by 50 to 1 TB, by 250 GB past that (an 8 TB drive in 77 steps); and [most] itself last.
List<int> diskSteps(int most) {
  final steps = <int>[];
  var g = 1;
  while (g * _gb <= most) {
    steps.add(g * _gb);
    g += g < 10 ? 1 : (g < 50 ? 5 : (g < 200 ? 10 : (g < 1000 ? 50 : 250)));
  }
  if (steps.isEmpty || steps.last < most) steps.add(math.max(HostLimits.leastDisk, most));
  return steps;
}

// --- the wizard ----------------------------------------------------------------------------------------------------

/// Settings › Host Relay's wizard: five steps, each one screen, back and next. What it is; storage; traffic; circles;
/// ready, with a pass phrase and Start relay. Opened again from the dashboard ([start] the limits it had).
class HostRelayWizard extends StatefulWidget {
  const HostRelayWizard({super.key, required this.host, required this.circles, this.start, this.onDone, this.onCancel, this.step = 0});
  final ManagedRelay host;
  final List<HostCircle> circles;
  final HostLimits? start;
  final VoidCallback? onDone, onCancel;

  /// The step it opens on (a test's pictures of each).
  final int step;

  @override
  State<HostRelayWizard> createState() => _HostRelayWizardState();
}

class _HostRelayWizardState extends State<HostRelayWizard> {
  late int _step = widget.step;
  late HostLimits _limits = widget.start ?? HostLimits(disk: 20 * _gb, wifiOnly: widget.host.phone || PlatformInfo.isAndroid);
  late final Set<String> _chosen = {...widget.host.circlesChosen};
  final _pass = TextEditingController();
  List<DriveChoice>? _drives;
  bool _busy = false;

  static const steps = 5;

  @override
  void initState() {
    super.initState();
    unawaited(widget.host.drives().then((d) {
      if (!mounted) return;
      setState(() {
        _drives = d;
        // The drive it had, or the app's own; the disk given brought within what is free there.
        final at = d.where((x) => x.path == _limits.drive || (x.own && _limits.drive.isEmpty)).firstOrNull ?? d.firstOrNull;
        if (at != null) _limits = _fitTo(at, _limits);
      });
    }, onError: (Object _) {
      if (mounted) setState(() => _drives = const []);
    }));
  }

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  HostLimits _fitTo(DriveChoice d, HostLimits l) {
    final most = math.max(HostLimits.leastDisk, d.most);
    return l.copyWith(drive: d.own ? '' : d.path, disk: l.disk.clamp(HostLimits.leastDisk, most));
  }

  Future<void> _finish() async {
    if (_busy) return;
    setState(() => _busy = true);
    final host = widget.host;
    final problem = await host.setLimits(_limits);
    if (!mounted) return;
    if (problem != null) {
      setState(() => _busy = false);
      return toast(context, problem, tone: GlacierToastTone.danger);
    }
    for (final c in widget.circles) {
      final on = _chosen.contains(c.room);
      if (on != host.circlesChosen.contains(c.room)) host.chooseCircle(c.room, on, name: c.name);
    }
    final phrase = _pass.text.trim();
    if (phrase.isNotEmpty) await host.setPass(phrase);
    if (!host.on) await host.setOn(true);
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, host.state == HostState.up ? 'Your circle relay is running'.t : host.problem ?? 'It couldn\'t start'.t, tone: host.state == HostState.up ? GlacierToastTone.neutral : GlacierToastTone.danger);
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final titles = ['What a circle relay is', 'Storage', 'Traffic', 'Circles', 'Ready'];
    final body = switch (_step) {
      0 => _what(context),
      1 => _storage(context),
      2 => _traffic(context),
      3 => _circles(context),
      _ => _ready(context),
    };
    return Column(
      key: ValueKey('host-step-$_step'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepHead(step: _step, of: steps, title: titles[_step]),
        SizedBox(height: t.space(4)),
        ...body.expand((w) => [w, SizedBox(height: t.space(5))]),
        _StepNav(
          back: _step == 0 ? widget.onCancel : () => setState(() => _step--),
          backLabel: _step == 0 ? 'Cancel' : 'Back',
          next: _step < steps - 1 ? () => setState(() => _step++) : (_busy ? null : _finish),
          // Save where it is already running (opened again from the dashboard, or a paired relay that's up; Matt,
          // 2026-12-06: "the last step of setting limits says 'start relay' even if the relay is already started").
          nextLabel: _step < steps - 1 ? 'Next' : (widget.host.on ? 'Save' : 'Start relay'),
          strong: _step == steps - 1 && !widget.host.on,
        ),
      ],
    );
  }

  Widget _icon(LucideIcon i) => AppIcon(i, size: 18);

  List<Widget> _what(BuildContext context) => [
        PaneSection(
          title: 'What it does for your circles',
          description: const Tr('Your computer becomes a relay for the circles you choose, beside Uplink\'s own.'),
          children: [
            SettingRow(icon: _icon(Lucide.history), label: 'Keeps their history', hint: const Tr('A month of each circle\'s chats, so members who were away catch up.')),
            SettingRow(icon: _icon(Lucide.send), label: 'Carries their messages and files', hint: const Tr('DMs between members too, and it carries on when Uplink\'s relays are down.')),
            SettingRow(icon: _icon(Lucide.hardDrive), label: 'Adds room to their Files spaces', hint: const Tr('Members keep using the space as now; it simply holds more.')),
            SettingRow(icon: _icon(Lucide.shield), label: 'Hides members\' addresses', hint: const Tr('It passes connections on for other members, so no one sees another\'s IP address.')),
          ],
        ),
        PaneSection(
          title: 'What it costs you',
          children: [
            SettingRow(icon: _icon(Lucide.database), label: 'The disk space you give it', hint: const Tr('Never more than you choose. Pause it, and the space stays yours.')),
            SettingRow(icon: _icon(Lucide.activity), label: 'Upload and download', hint: const Tr('Capped per second and per month, as you choose.')),
            SettingRow(icon: _icon(Lucide.laptop), label: 'This device kept on', hint: const Tr('It runs while Uplink is open. The circle carries on without it.')),
          ],
        ),
        PaneSection(
          title: 'What you can and can\'t see',
          children: [
            SettingRow(icon: _icon(Lucide.lock), label: 'Nothing anyone says', hint: const Tr('Everything it carries is sealed on the sender\'s device.')),
            SettingRow(icon: _icon(Lucide.eyeOff), label: 'No one\'s address', hint: const Tr('You never see a member\'s IP address, and they never see yours.')),
            SettingRow(icon: _icon(Lucide.gauge), label: 'Only how much each circle uses', hint: const Tr('Its share of traffic and storage, never who sent what.')),
          ],
        ),
      ];

  List<Widget> _storage(BuildContext context) {
    final drives = _drives;
    final at = drives?.where((d) => (d.own && _limits.drive.isEmpty) || d.path == _limits.drive).firstOrNull;
    return [
      if (drives != null && drives.length > 1)
        PaneSection(
          title: 'Drive',
          children: [
            for (final (i, d) in drives.indexed)
              SettingRow(
                key: ValueKey('host-drive-$i'),
                icon: _icon(Lucide.hardDrive),
                label: d.own ? '{drive} (this app\'s)'.tf({'drive': d.mount}) : d.mount,
                hint: Text('{free} free of {total}'.tf({'free': sizeWords(d.free), 'total': sizeWords(d.total)})),
                control: Pick(checked: identical(d, at), label: d.mount, onPress: () => setState(() => _limits = _fitTo(d, _limits))),
              ),
          ],
        ),
      HostDiskBox(limits: _limits, drive: at, onChanged: (l) => setState(() => _limits = l), phone: widget.host.phone),
    ];
  }

  List<Widget> _traffic(BuildContext context) => [HostTrafficBox(limits: _limits, onChanged: (l) => setState(() => _limits = l), phone: widget.host.phone || PlatformInfo.isAndroid)];

  List<Widget> _circles(BuildContext context) {
    final circles = widget.circles;
    return [
      PaneSection(
        title: 'Offer it to',
        description: const Tr('Each circle\'s owner or an admin accepts it before members use it. Offers go out once you start the relay.'),
        footer: circles.isEmpty ? null : Text(_chosen.isEmpty ? 'None chosen yet: you can offer it later from the dashboard.'.t : 'Waiting to be offered: {n}'.tf({'n': _chosen.length})),
        children: [
          if (circles.isEmpty) SettingRow(icon: _icon(Lucide.users), label: 'You aren\'t in any circles yet', hint: const Tr('Join or make one, then offer it your relay.')),
          for (final c in circles)
            SettingRow(
              key: ValueKey('host-circle-${_short(c.room)}'),
              icon: _icon(Lucide.users),
              label: c.name,
              hint: Text(_circleLine(c)),
              control: GlacierSwitch(checked: _chosen.contains(c.room), ariaLabel: c.name, onCheckedChange: (on) => setState(() => on ? _chosen.add(c.room) : _chosen.remove(c.room))),
            ),
        ],
      ),
      if (_chosen.isNotEmpty || _limits.public) HostSharesBox(limits: _limits, circles: [for (final c in circles) if (_chosen.contains(c.room)) c], onChanged: (l) => setState(() => _limits = l)),
      PaneSection(children: [directWhenDownRow(_limits.directWhenDown, (v) => setState(() => _limits = _limits.copyWith(directWhenDown: v)))]),
    ];
  }

  List<Widget> _ready(BuildContext context) {
    final t = context.tokens;
    final l = _limits;
    final drive = _drives?.where((d) => (d.own && l.drive.isEmpty) || d.path == l.drive).firstOrNull;
    final chosen = widget.circles.where((c) => _chosen.contains(c.room)).map((c) => c.name).toList();
    return [
      PaneSection(
        title: 'Your choices',
        children: [
          SettingRow(key: const ValueKey('host-ready-disk'), icon: _icon(Lucide.database), label: 'Storage', value: Text(sizeWords(l.disk)), hint: Text(drive == null ? holdsWords(l) : '{size} on {drive}'.tf({'size': sizeWords(l.disk), 'drive': drive.mount}))),
          SettingRow(icon: _icon(Lucide.arrowUp), label: 'Upload', value: Text(_rateChoice(l.up))),
          SettingRow(icon: _icon(Lucide.arrowDown), label: 'Download', value: Text(_rateChoice(l.down))),
          SettingRow(icon: _icon(Lucide.calendarDays), label: 'Each month', value: Text(_monthChoice(l.month)), hint: l.month == 0 ? null : Text('Starts again on day {n}'.tf({'n': l.resetDay}))),
          SettingRow(icon: _icon(Lucide.wifi), label: 'Only on Wi-Fi or Ethernet', value: Text(l.wifiOnly ? 'On'.t : 'Off'.t)),
          SettingRow(icon: _icon(Lucide.users), label: 'Circles', value: Text('${chosen.length}'), hint: chosen.isEmpty ? const Tr('None yet') : Text(chosen.join(', '))),
        ],
      ),
      if (!widget.host.remote)
      PaneSection(
        title: 'Pass phrase',
        description: const Tr('Optional. Only those you give it to can use your relay directly; your circles reach it either way.'),
        children: [
          SettingRowBox(
            child: GlacierInput(key: const ValueKey('host-wizard-pass'), controller: _pass, type: GlacierInputType.password, placeholder: 'A long pass phrase'.t, ariaLabel: 'The relay\'s pass phrase'.t, autoCorrect: false, size: GlacierFieldSize.md),
          ),
        ],
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: t.space(2)),
        child: Tr('It starts at once, and opens its dashboard: everything it does, and every limit, is there.', style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
      ),
    ];
  }
}

String _circleLine(HostCircle c) {
  final members = c.members == 1 ? '1 member'.t : '{n} members'.tf({'n': c.members});
  if (c.mine) return '$members · ${'Yours'.t}';
  if (c.owner.isEmpty) return members;
  return '$members · ${'Owned by {name}'.tf({'name': ownWords(c.owner)})}';
}

/// "Step 2 of 5", the step's title, and five marks, the steps done and this one filled.
class _StepHead extends StatelessWidget {
  const _StepHead({required this.step, required this.of, required this.title});
  final int step, of;
  final String title;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final titleSize = t.fontSize('2xl');
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.space(2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Step {n} of {all}'.tf({'n': step + 1, 'all': of}), key: const ValueKey('host-step-count'), style: pageText(t, t.fontSize('sm'), weight: 'medium', color: t.color('app-ink-3'))),
        SizedBox(height: t.space(1)),
        Text(title.t, style: pageText(t, titleSize, weight: 'semibold', height: 1.15, tracking: t.len('app-tracking-title', em: titleSize))),
        SizedBox(height: t.space(3)),
        Row(children: [
          for (var i = 0; i < of; i++) ...[
            if (i > 0) SizedBox(width: t.space(1)),
            Expanded(
              child: Container(height: 4, decoration: BoxDecoration(color: i <= step ? t.color('app-ink') : t.color('app-paper-3'), borderRadius: BorderRadius.circular(2))),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// Back and next at the foot of a step: back a quiet button, next a button in ink.
class _StepNav extends StatelessWidget {
  const _StepNav({required this.back, required this.backLabel, required this.next, required this.nextLabel, this.strong = false});
  final VoidCallback? back, next;
  final String backLabel, nextLabel;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.space(2)),
      child: Row(children: [
        if (back != null) InkButton(key: const ValueKey('host-back'), label: backLabel, onPressed: back, quiet: true),
        const Spacer(),
        InkButton(key: const ValueKey('host-next'), label: nextLabel, onPressed: next, icon: strong ? Lucide.play : null),
      ]),
    );
  }
}

/// A button in the look's ink (Graphite's accent: white on dark, black on light), the paper's colour on it.
class InkButton extends StatelessWidget {
  const InkButton({super.key, required this.label, required this.onPressed, this.icon, this.quiet = false});
  final String label;
  final VoidCallback? onPressed;
  final LucideIcon? icon;

  /// On the page's paper with a line round it, for the lesser of two.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ink = t.color('app-ink'), paper = t.color('app-paper');
    final off = onPressed == null;
    return GlacierPressable(
      onPressed: onPressed,
      builder: (context, state) => GlacierFocusRing(
        visible: state.focused,
        radius: t.radius('md'),
        child: AnimatedOpacity(
          duration: t.duration('glacier-duration-fast'),
          opacity: off ? 0.45 : (state.pressed ? 0.8 : 1),
          child: Container(
            constraints: BoxConstraints(minHeight: t.space(10)),
            padding: EdgeInsets.symmetric(horizontal: t.space(4)),
            decoration: BoxDecoration(
              color: quiet ? t.color('app-paper-2') : ink,
              borderRadius: BorderRadius.circular(t.radius('md')),
              border: quiet ? Border.all(color: t.color('glacier-border-subtle'), width: t.len('glacier-hairline')) : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[AppIcon(icon!, size: 16, color: quiet ? ink : paper), SizedBox(width: t.space(2))],
              Text(label.t, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: quiet ? ink : paper)),
            ]),
          ),
        ),
      ),
    );
  }
}

// --- the limits' boxes, the wizard's and the dashboard's -----------------------------------------------------------

/// How much disk the relay may use: a slider from 1 GB to all that is free on [drive] (and what it keeps there), in steps, and what that
/// holds. Re-checked while it runs: within 5% of full it takes no new files.
class HostDiskBox extends StatelessWidget {
  const HostDiskBox({super.key, required this.limits, required this.onChanged, this.drive, this.phone = false});
  final HostLimits limits;
  final ValueChanged<HostLimits> onChanged;
  final DriveChoice? drive;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final most = drive == null ? math.max(limits.disk, 100 * _gb) : math.max(HostLimits.leastDisk, drive!.most);
    final steps = diskSteps(most);
    var at = steps.indexWhere((s) => s >= limits.disk);
    if (at < 0) at = steps.length - 1;
    return PaneSection(
      title: 'Storage',
      description: Text(phone ? 'It keeps everything in Uplink\'s own files on this phone.'.t : (drive == null ? 'How much of this drive it may use.'.t : '{free} free on {drive}.'.tf({'free': sizeWords(drive!.free), 'drive': drive!.mount}))),
      footer: const Tr('If the drive gets within 5% of full, it stops taking new files and says so.'),
      children: [
        SettingRowBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(sizeWords(steps[at]), key: const ValueKey('host-disk-value'), style: pageText(t, t.fontSize('2xl'), weight: 'semibold')),
              const Spacer(),
              Text('of {most}'.tf({'most': sizeWords(most)}), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-3'))),
            ]),
            SizedBox(height: t.space(2)),
            StepSlider(key: const ValueKey('host-disk'), steps: steps.length, at: at, label: 'Storage for the relay'.t, valueOf: (i) => sizeWords(steps[i]), onChanged: (i) => onChanged(limits.copyWith(disk: steps[i]))),
            SizedBox(height: t.space(2)),
            Text(holdsWords(limits.copyWith(disk: steps[at])), key: const ValueKey('host-disk-holds'), style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
          ]),
        ),
        SettingRow(icon: const AppIcon(Lucide.history, size: 18), label: 'History', value: Text(sizeWords(limits.copyWith(disk: steps[at]).historyBytes))),
        SettingRow(icon: const AppIcon(Lucide.folder, size: 18), label: 'Files', value: Text(sizeWords(limits.copyWith(disk: steps[at]).filesBytes))),
        SettingRow(icon: const AppIcon(Lucide.mail, size: 18), label: 'Held DMs', value: Text(sizeWords(limits.copyWith(disk: steps[at]).heldBytes))),
      ],
    );
  }
}

/// Upload and download caps, a monthly total with the day it starts again, and Wi-Fi or Ethernet only (always on a
/// phone, where mobile data is never used); a line says what the choice carries.
class HostTrafficBox extends StatelessWidget {
  const HostTrafficBox({super.key, required this.limits, required this.onChanged, this.phone = false});
  final HostLimits limits;
  final ValueChanged<HostLimits> onChanged;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget seg(String key, List<int> values, int now, String Function(int) words, ValueChanged<int> pick, String label) {
      final shown = values.contains(now) ? values : ([...values, now]..sort());
      return GlacierSegmentedControl(
        key: ValueKey(key),
        fullWidth: true,
        size: GlacierSegmentedSize.sm,
        ariaLabel: label.t,
        value: '$now',
        options: [for (final v in shown) GlacierSegmentedOption(value: '$v', label: Text(words(v), maxLines: 1, overflow: TextOverflow.ellipsis))],
        onValueChange: (v) => pick(int.parse(v)),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      PaneSection(
        title: 'Speed',
        footer: Text(carriesWords(limits), key: const ValueKey('host-carries')),
        children: [
          SettingRow(icon: const AppIcon(Lucide.arrowUp, size: 18), label: 'Upload', hint: const Tr('What leaves this device for your circles.'), layout: SettingRowLayout.stacked, control: seg('host-up', rateChoices, limits.up, _rateChoice, (v) => onChanged(limits.copyWith(up: v)), 'Upload')),
          SettingRow(icon: const AppIcon(Lucide.arrowDown, size: 18), label: 'Download', hint: const Tr('What comes in from them.'), layout: SettingRowLayout.stacked, control: seg('host-down', rateChoices, limits.down, _rateChoice, (v) => onChanged(limits.copyWith(down: v)), 'Download')),
        ],
      ),
      SizedBox(height: t.space(5)),
      PaneSection(
        title: 'Each month',
        footer: limits.month == 0 ? null : const Tr('At the cap it stops carrying live traffic and hops, and serves its circles\' history and files slowly until the month starts again.'),
        children: [
          SettingRow(icon: const AppIcon(Lucide.calendarDays, size: 18), label: 'Monthly total', hint: const Tr('Up and down together.'), layout: SettingRowLayout.stacked, control: seg('host-month', monthChoices, limits.month, _monthChoice, (v) => onChanged(limits.copyWith(month: v)), 'Monthly total')),
          if (limits.month > 0)
            SettingRow(
              key: const ValueKey('host-reset'),
              icon: const AppIcon(Lucide.rotateCcw, size: 18),
              label: 'Starts again on',
              control: Row(mainAxisSize: MainAxisSize.min, children: [
                IconTap(icon: Lucide.minus, label: 'A day earlier'.t, onPressed: limits.resetDay <= 1 ? null : () => onChanged(limits.copyWith(resetDay: limits.resetDay - 1))),
                SizedBox(width: t.space(16), child: Text('Day {n}'.tf({'n': limits.resetDay}), key: const ValueKey('host-reset-day'), textAlign: TextAlign.center, style: pageText(t, t.fontSize('sm'), weight: 'medium'))),
                IconTap(icon: Lucide.plus, label: 'A day later'.t, onPressed: limits.resetDay >= 28 ? null : () => onChanged(limits.copyWith(resetDay: limits.resetDay + 1))),
              ]),
            ),
          SettingRow(
            key: const ValueKey('host-wifi'),
            icon: const AppIcon(Lucide.wifi, size: 18),
            label: 'Only on Wi-Fi or Ethernet',
            hint: Text(phone ? 'Always, on a phone: mobile data is never used.'.t : 'It pauses while this device has neither.'.t),
            control: GlacierSwitch(checked: phone || limits.wifiOnly, disabled: phone, ariaLabel: 'Only on Wi-Fi or Ethernet'.t, onCheckedChange: (v) => onChanged(limits.copyWith(wifiOnly: v))),
          ),
        ],
      ),
    ]);
  }
}

/// A slider over [steps] places, dragged or tapped along its track, its start where a line starts (the right, in a
/// language written right to left).
class StepSlider extends StatelessWidget {
  const StepSlider({super.key, required this.steps, required this.at, required this.onChanged, required this.label, required this.valueOf});
  final int steps, at;
  final ValueChanged<int> onChanged;
  final String label;
  final String Function(int) valueOf;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final last = math.max(1, steps - 1);
    return Semantics(
      label: label,
      value: valueOf(at),
      increasedValue: valueOf(math.min(steps - 1, at + 1)),
      decreasedValue: valueOf(math.max(0, at - 1)),
      onIncrease: at < steps - 1 ? () => onChanged(at + 1) : null,
      onDecrease: at > 0 ? () => onChanged(at - 1) : null,
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        void to(double x) {
          final f = ((rtl ? w - x : x) / w).clamp(0.0, 1.0);
          final i = (f * last).round();
          if (i != at) onChanged(i);
        }

        final frac = at / last;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => to(d.localPosition.dx),
          onHorizontalDragUpdate: (d) => to(d.localPosition.dx),
          child: SizedBox(
            height: 32,
            child: Stack(alignment: AlignmentDirectional.centerStart, children: [
              Container(height: 6, decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(3))),
              Container(width: w * frac, height: 6, decoration: BoxDecoration(color: t.color('app-ink'), borderRadius: BorderRadius.circular(3))),
              PositionedDirectional(
                start: (w * frac - 11).clamp(0.0, math.max(0.0, w - 22)),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: t.color('app-paper'), border: Border.all(color: t.color('app-ink'), width: 2), boxShadow: t.shadowOf('0 1px 4px rgba(0,0,0,0.2)')),
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }
}

/// How the disk given is divided (docs/CIRCLE_RELAYS.md, section 9): a share for "Everyone on Uplink" where the relay
/// is shared with everyone, and for each circle it serves, each a weight from 1 to [mostWeight] (evenly by default),
/// with what that comes to. A share not used lends its room to the others. [used]: what each keeps now, on the
/// dashboard.
class HostSharesBox extends StatelessWidget {
  const HostSharesBox({super.key, required this.limits, required this.circles, required this.onChanged, this.used});
  final HostLimits limits;

  /// The circles it serves (or is offered to), in the order listed.
  final List<HostCircle> circles;
  final ValueChanged<HostLimits> onChanged;
  final Map<String, int>? used;

  static const mostWeight = 10;

  /// The shares listed, by key, with each one's name: the public's first.
  static List<(String, String)> keysOf(HostLimits limits, List<HostCircle> circles) => [
        if (limits.public) (HostLimits.publicShare, 'Everyone on Uplink'.t),
        for (final c in circles) (c.room, c.name),
      ];

  @override
  Widget build(BuildContext context) {
    final keys = keysOf(limits, circles);
    if (keys.isEmpty) return const SizedBox.shrink();
    final bytes = limits.shareBytes([for (final (k, _) in keys) k]);
    return PaneSection(
      key: const ValueKey('host-shares'),
      title: 'Dividing the disk',
      description: const Tr('A share for each, evenly unless you choose. One not used lends its room to the others until it needs it back.'),
      children: [
        for (final (key, name) in keys)
          SettingRow(
            key: ValueKey('host-share-${key == HostLimits.publicShare ? key : _short(key)}'),
            icon: AppIcon(key == HostLimits.publicShare ? Lucide.globe : Lucide.users, size: 18),
            label: name,
            value: Text(used == null ? sizeWords(bytes[key] ?? 0) : '{used} of {share}'.tf({'used': sizeWords(used![key] ?? 0), 'share': sizeWords(bytes[key] ?? 0)}), key: ValueKey('host-share-size-${key == HostLimits.publicShare ? key : _short(key)}')),
            layout: SettingRowLayout.stacked,
            control: StepSlider(
              steps: mostWeight,
              at: limits.weightOf(key).clamp(1, mostWeight) - 1,
              label: '{name}\'s share'.tf({'name': name}),
              valueOf: (i) => sizeWords(limits.copyWith(shares: {...limits.shares, key: i + 1}).shareBytes([for (final (k, _) in keys) k])[key] ?? 0),
              onChanged: (i) => onChanged(limits.copyWith(shares: {...limits.shares, key: i + 1})),
            ),
          ),
      ],
    );
  }
}

// --- the dashboard -------------------------------------------------------------------------------------------------

/// Settings › Host Relay's dashboard: how it stands and a pause button, with its health; traffic live over a minute,
/// an hour and a day, the month against its cap and by kind; storage by kind and by circle; circles with their state;
/// hops; the limits, changed in place; and what happened lately. Then how it is reached (the local network, Direct,
/// its pass phrase), as Settings › Routes had it.
class HostRelayDashboard extends StatefulWidget {
  const HostRelayDashboard({super.key, required this.host, required this.circles, this.now, this.onSetUpAgain, this.reach = true, this.stateOf, this.openUplinkRelay});
  final ManagedRelay host;
  final List<HostCircle> circles;
  final DateTime Function()? now;
  final VoidCallback? onSetUpAgain;

  /// Whether how it is reached is drawn below (the routes' own sections; a test's pictures leave them out).
  final bool reach;

  /// How a circle stands with the relay, by its room hash: the circles' own answers ([RelayOffers.stateOf]) unless a
  /// test gives its own; the host's where neither does.
  final HostCircleState Function(String room)? stateOf;

  /// Opens Uplink Relay, where the relay was moved to it; `open -a` unless a test gives its own.
  final Future<void> Function()? openUplinkRelay;

  @override
  State<HostRelayDashboard> createState() => _HostRelayDashboardState();
}

class _HostRelayDashboardState extends State<HostRelayDashboard> {
  TrafficView _span = TrafficView.minute;
  HostLimits? _draft;
  List<DriveChoice> _drives = const [];
  bool _editLimits = false, _allActivity = false, _reach = false, _moving = false;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  HostCircleState _stateOf(String room) => (widget.stateOf ?? widget.host.circleState)(room);

  @override
  void initState() {
    super.initState();
    unawaited(widget.host.drives().then((d) {
      if (mounted) setState(() => _drives = d);
    }, onError: (Object _) {}));
  }

  /// The circles it serves or is offered to: chosen, and not declined.
  List<HostCircle> get _served => [for (final c in widget.circles) if (widget.host.circlesChosen.contains(c.room) && _stateOf(c.room) != HostCircleState.declined) c];

  /// The drive its files are on, with what it keeps there: the most it may be given is all of that.
  DriveChoice? _driveOf(HostLimits l) {
    final d = _drives.where((x) => l.drive.isEmpty ? x.own : x.path == l.drive).firstOrNull;
    if (d == null) return null;
    return DriveChoice(mount: d.mount, path: d.path, total: d.total, free: d.free, own: d.own, kept: widget.host.stats.value.used);
  }

  SharedWithUplinkRelay? get _shared {
    final h = widget.host;
    return h is SharedWithUplinkRelay ? h as SharedWithUplinkRelay : null;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final host = widget.host;
    return ValueListenableBuilder<RelayStats>(
      valueListenable: host.stats,
      builder: (context, s, _) {
        final away = _shared?.handedAway ?? false;
        final sections = [
          away ? _awayTop(context) : _top(context, s),
          if (!away) _tiles(context, s),
          if (!away) _trafficSection(context, s),
          _circlesSection(context, s),
          ..._limitsSections(context),
          if (!away) _activitySection(context),
          if (widget.reach && host is RelayHosting && !away) ..._reachSections(context),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [for (final (i, w) in sections.indexed) ...[if (i > 0) SizedBox(height: t.space(5)), w]],
        );
      },
    );
  }

  Widget _icon(LucideIcon i) => AppIcon(i, size: 18);

  /// Where the person moved the relay to Uplink Relay: whether it runs there, and the ways to open it or take it back,
  /// in place of the counts this app doesn't have.
  Widget _awayTop(BuildContext context) {
    final t = context.tokens;
    final shared = _shared!;
    final runs = shared.otherSideRuns;
    Future<void> open() => (widget.openUplinkRelay ?? UplinkRelaySection.openApp)();
    Future<void> back() async {
      if (_moving) return;
      setState(() => _moving = true);
      try {
        await shared.runIn(uplinkRelay: false);
      } finally {
        if (mounted) setState(() => _moving = false);
      }
    }

    return PaneSection(children: [
      PaneHero(
        key: const ValueKey('host-hero'),
        glyph: AppIcon(runs ? Lucide.laptop : Lucide.triangleAlert, size: 22),
        title: runs ? 'Running in Uplink Relay'.t : 'Uplink Relay isn\'t open'.t,
        meta: Text(runs ? 'It keeps going with Uplink closed. Its counts are in Uplink Relay\'s window.'.t : 'The relay is set to run there, so nothing runs it now. Open Uplink Relay, or run it here.'.t),
        status: runs ? PaneHeroStatus('In the menu bar'.t, pulse: true) : null,
      ),
      SettingRowBox(
        child: Wrap(spacing: t.space(2), runSpacing: t.space(2), children: [
          InkButton(key: const ValueKey('host-away-open'), label: 'Open Uplink Relay', icon: Lucide.externalLink, quiet: !runs ? false : true, onPressed: () => unawaited(open())),
          InkButton(key: const ValueKey('host-away-back'), label: 'Run it here', icon: Lucide.undo2, quiet: true, onPressed: _moving ? null : () => unawaited(back())),
        ]),
      ),
    ]);
  }

  Widget _top(BuildContext context, RelayStats s) {
    final t = context.tokens;
    final host = widget.host;
    final up = host.state == HostState.up;
    final since = host.runningSince;
    final via = host.viaLink.kind;
    final linkOk = via == ViaKind.stays || via == ViaKind.linkedOnly;
    return PaneSection(
      children: [
        PaneHero(
          key: const ValueKey('host-hero'),
          glyph: AppIcon(up ? Lucide.hardDrive : (host.state == HostState.failed ? Lucide.triangleAlert : Lucide.pause), size: 22),
          title: up ? 'Running'.t : (host.on ? hostStateWords(host).t : 'Paused'.t),
          meta: Text(up && since != null ? 'For {time}'.tf({'time': _forWords(_now.difference(since))}) : (host.on ? (host.problem ?? '').t : 'Your circles carry on through Uplink\'s relays.'.t)),
          status: s.capped ? PaneHeroStatus('Month\'s cap reached: trickling until it starts again'.t) : (s.diskLow ? PaneHeroStatus('Drive nearly full: no new files'.t) : (up ? PaneHeroStatus('{n} connected'.tf({'n': s.connections}), pulse: true) : null)),
          trailing: InkButton(
            key: const ValueKey('host-pause'),
            label: host.on ? 'Pause' : 'Resume',
            icon: host.on ? Lucide.pause : Lucide.play,
            quiet: host.on,
            onPressed: () => unawaited(host.setOn(!host.on)),
          ),
        ),
        SettingRowBox(
          child: Wrap(spacing: t.space(2), runSpacing: t.space(2), children: [
            _Health(
              key: const ValueKey('host-health-link'),
              icon: Lucide.globe,
              label: 'Linked'.t,
              hint: switch (via) {
                ViaKind.stays => 'Linked: its circles reach it through them.'.t,
                ViaKind.linkedOnly => 'Linked, not yet taken as a circle relay.'.t,
                ViaKind.linking => 'Linking…'.t,
                ViaKind.refused => 'Refused for now.'.t,
                ViaKind.down => 'Can\'t reach them just now.'.t,
                ViaKind.off => 'While it runs.'.t,
              },
              ok: linkOk,
              warn: via == ViaKind.linking,
            ),
            _Health(
              key: const ValueKey('host-health-reach'),
              icon: Lucide.route,
              label: 'Reachable'.t,
              hint: up ? 'Through its own link out: no port opened on your network.'.t : 'While it runs.'.t,
              ok: up && via != ViaKind.down && via != ViaKind.refused,
            ),
            _Health(
              key: const ValueKey('host-health-disk'),
              icon: Lucide.hardDrive,
              label: s.driveFree == null ? 'Disk'.t : '{free} free'.tf({'free': sizeWords(s.driveFree!)}),
              hint: s.diskLow ? 'Nearly full: it takes no new files until there is room.'.t : (s.driveFree == null ? 'While it runs.'.t : '{free} free of {total}'.tf({'free': sizeWords(s.driveFree!), 'total': sizeWords(s.driveTotal ?? 0)})),
              ok: !s.diskLow && s.driveFree != null,
              warn: s.diskLow,
            ),
          ]),
        ),
      ],
    );
  }

  /// The counts at a glance, in tiles: the rates, the month, storage, connections and hops.
  Widget _tiles(BuildContext context, RelayStats s) {
    final t = context.tokens;
    final given = s.given == 0 ? (widget.host.limits?.disk ?? 0) : s.given;
    final tiles = [
      _Tile(icon: Lucide.arrowUp, label: 'Upload'.t, value: rateWords(s.up), sub: 'Now'.t),
      _Tile(icon: Lucide.arrowDown, label: 'Download'.t, value: rateWords(s.down), sub: 'Now'.t),
      _Tile(
        key: const ValueKey('host-month-used'),
        icon: Lucide.calendarDays,
        label: 'This month'.t,
        value: sizeWords(s.monthTotal),
        sub: s.monthCap == 0 ? (s.resets == null ? 'No monthly cap'.t : 'Starts again on {date}'.tf({'date': _dayWords(s.resets!)})) : 'of {cap}'.tf({'cap': sizeWords(s.monthCap)}),
        part: s.monthCap == 0 ? null : (math.min(s.monthTotal, s.monthCap) / math.max(1, s.monthCap)),
        warn: s.capped,
      ),
      _Tile(
        key: const ValueKey('host-storage-used'),
        icon: Lucide.database,
        label: 'Storage'.t,
        value: sizeWords(s.used),
        sub: 'of {given}'.tf({'given': sizeWords(given)}),
        part: given == 0 ? 0 : math.min(1.0, s.used / given),
        warn: s.diskLow,
      ),
      _Tile(icon: Lucide.users, label: 'Connected'.t, value: '${s.connections}', sub: 'Installs signed in'.t),
      _Tile(key: const ValueKey('host-hops-now'), icon: Lucide.route, label: 'Hops now'.t, value: '${s.hopsNow}', sub: '{n} in all'.tf({'n': s.hopsAll})),
    ];
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth >= 900 ? 6 : (box.maxWidth >= 560 ? 3 : 2);
      final gap = t.space(2);
      final w = (box.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(spacing: gap, runSpacing: gap, children: [for (final tile in tiles) SizedBox(width: w, child: tile)]);
    });
  }

  Widget _trafficSection(BuildContext context, RelayStats s) {
    final t = context.tokens;
    final series = switch (_span) {
      TrafficView.minute => s.minute,
      TrafficView.hour => s.hour,
      TrafficView.day => s.day,
    };
    final stepSecs = switch (_span) {
      TrafficView.minute => 1,
      TrafficView.hour => 60,
      TrafficView.day => 900,
    };
    final kinds = [
      ('Messages'.t, s.messages, Lucide.messageSquare),
      ('Files'.t, s.files, Lucide.folder),
      ('Hops'.t, s.hops, Lucide.route),
      ('History catch-up'.t, s.history, Lucide.history),
    ];
    final allKinds = math.max(1, kinds.fold<int>(0, (n, k) => n + k.$2));
    return PaneSection(
      title: 'Traffic',
      description: const Tr('By circle and by kind, never by person.'),
      children: [
        SettingRowBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              _Legend(color: t.color('app-ink'), label: 'Up'.t),
              SizedBox(width: t.space(3)),
              _Legend(color: t.color('app-ink-3'), label: 'Down'.t),
              const Spacer(),
              SizedBox(
                width: t.lenOf('13rem'),
                child: GlacierSegmentedControl(
                  key: const ValueKey('host-span'),
                  size: GlacierSegmentedSize.sm,
                  fullWidth: true,
                  ariaLabel: 'Over the last'.t,
                  value: _span.name,
                  options: [
                    GlacierSegmentedOption(value: 'minute', label: Tr('Minute')),
                    GlacierSegmentedOption(value: 'hour', label: Tr('Hour')),
                    GlacierSegmentedOption(value: 'day', label: Tr('Day')),
                  ],
                  onValueChange: (v) => setState(() => _span = TrafficView.values.byName(v)),
                ),
              ),
            ]),
            SizedBox(height: t.space(3)),
            SizedBox(height: t.lenOf('8rem'), child: TrafficChart(key: const ValueKey('host-chart'), series: series, stepSecs: stepSecs, slots: switch (_span) { TrafficView.minute => 60, TrafficView.hour => 60, TrafficView.day => 96 })),
            SizedBox(height: t.space(3)),
            // This month by kind, as a legend under the chart: one line, not a row each.
            Wrap(spacing: t.space(4), runSpacing: t.space(2), children: [
              for (final (name, bytes, icon) in kinds) _Kind(icon: icon, label: name, value: sizeWords(bytes), part: bytes / allKinds),
            ]),
          ]),
        ),
      ],
    );
  }

  Widget _circlesSection(BuildContext context, RelayStats s) {
    final host = widget.host;
    final chosen = [for (final c in widget.circles) if (host.circlesChosen.contains(c.room)) c];
    final others = [for (final c in widget.circles) if (!host.circlesChosen.contains(c.room)) c];
    return PaneSection(
      title: 'Circles',
      description: const Tr('Each one you turn on gets an offer in its chat; where you\'re its owner or an admin it is accepted at once. Turn one off and its members stop using the relay.'),
      children: [
        if (chosen.isEmpty) SettingRow(icon: _icon(Lucide.users), label: 'Not offered to any circle yet', hint: const Tr('Offer it to one below.')),
        for (final c in chosen)
          SettingRow(
            key: ValueKey('host-dash-circle-${_short(c.room)}'),
            icon: _icon(_circleIcon(_stateOf(c.room))),
            label: c.name,
            labelAfter: Padding(padding: const EdgeInsetsDirectional.only(start: 8), child: _StatePill(state: _stateOf(c.room))),
            hint: Text('{traffic} this month · {disk} kept'.tf({'traffic': sizeWords(s.trafficOf(c.rooms)), 'disk': sizeWords(s.diskOf(c.rooms))})),
            control: GlacierSwitch(checked: true, ariaLabel: c.name, onCheckedChange: (_) => host.chooseCircle(c.room, false, name: c.name)),
          ),
        if (others.isNotEmpty) SettingRow(key: const ValueKey('host-offer-more'), icon: _icon(Lucide.plus), label: 'Offer it to another circle', hint: Text('{n} more you\'re in'.tf({'n': others.length})), onPress: () => _offerMore(context, others)),
        if (host.limits case final kept?) directWhenDownRow(kept.directWhenDown, (v) => host.setLimits(kept.copyWith(directWhenDown: v))),
      ],
    );
  }

  Future<void> _offerMore(BuildContext context, List<HostCircle> others) => showChoices(
        context,
        title: 'Offer your relay to'.t,
        choices: [for (final c in others) Choice(c.name, Lucide.users, () => widget.host.chooseCircle(c.room, true, name: c.name), hint: _circleLine(c))],
      );

  List<Widget> _limitsSections(BuildContext context) {
    final t = context.tokens;
    final kept = widget.host.limits;
    if (kept == null) {
      return [
        PaneSection(title: 'Limits', children: [SettingRow(key: const ValueKey('host-set-up'), icon: _icon(Lucide.slidersHorizontal), label: 'Set its limits', hint: const Tr('Disk, speed and a monthly total, and the circles it serves.'), onPress: widget.onSetUpAgain)]),
      ];
    }
    final draft = _draft ?? kept;
    final changed = draft != kept;
    String cap(int v) => v == 0 ? 'No cap'.t : rateWords(v);
    final summary = PaneSection(
      title: 'Limits',
      children: [
        SettingRowBox(
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Wrap(spacing: t.space(4), runSpacing: t.space(2), children: [
                _Kind(icon: Lucide.hardDrive, label: 'Disk'.t, value: sizeWords(kept.disk)),
                _Kind(icon: Lucide.arrowUp, label: 'Upload'.t, value: cap(kept.up)),
                _Kind(icon: Lucide.arrowDown, label: 'Download'.t, value: cap(kept.down)),
                _Kind(icon: Lucide.calendarDays, label: 'Month'.t, value: kept.month == 0 ? 'No cap'.t : sizeWords(kept.month)),
                if (kept.public) _Kind(icon: Lucide.globe, label: 'Everyone'.t, value: 'Shared'.t),
              ]),
            ),
            SizedBox(width: t.space(3)),
            InkButton(
              key: const ValueKey('host-limits-edit'),
              label: _editLimits ? 'Done' : 'Edit',
              icon: _editLimits ? Lucide.check : Lucide.slidersHorizontal,
              quiet: true,
              onPressed: () => setState(() {
                _editLimits = !_editLimits;
                if (!_editLimits) _draft = null;
              }),
            ),
          ]),
        ),
      ],
    );
    if (!_editLimits) return [summary];
    return [
      summary,
      HostDiskBox(limits: draft, drive: _driveOf(draft), phone: widget.host.phone, onChanged: (l) => setState(() => _draft = l)),
      HostSharesBox(limits: draft, circles: _served, used: widget.host.stats.value.diskByRoom, onChanged: (l) => setState(() => _draft = l)),
      HostTrafficBox(limits: draft, phone: widget.host.phone || PlatformInfo.isAndroid, onChanged: (l) => setState(() => _draft = l)),
      if (changed)
        Padding(
          padding: EdgeInsets.symmetric(horizontal: t.space(2)),
          child: Row(children: [
            InkButton(key: const ValueKey('host-limits-undo'), label: 'Undo', onPressed: () => setState(() => _draft = null), quiet: true),
            const Spacer(),
            InkButton(
              key: const ValueKey('host-limits-save'),
              label: 'Save limits',
              onPressed: () async {
                final problem = await widget.host.setLimits(draft);
                if (!context.mounted) return;
                setState(() {
                  _draft = null;
                  if (problem == null) _editLimits = false;
                });
                toast(context, problem ?? 'Its new limits are in place'.t, tone: problem == null ? GlacierToastTone.neutral : GlacierToastTone.danger);
              },
            ),
          ]),
        ),
    ];
  }

  Widget _activitySection(BuildContext context) {
    final all = widget.host.activity.take(12).toList();
    final shown = _allActivity ? all : all.take(4).toList();
    return PaneSection(
      title: 'Activity',
      children: [
        if (all.isEmpty) SettingRow(icon: _icon(Lucide.history), label: 'Nothing yet'),
        for (final (i, a) in shown.indexed) SettingRow(key: ValueKey('host-activity-$i'), icon: _icon(_activityIcon(a.event)), label: activityWords(a), value: Text(_whenWords(a.at, _now))),
        if (all.length > 4)
          SettingRow(
            key: const ValueKey('host-activity-more'),
            icon: _icon(_allActivity ? Lucide.chevronUp : Lucide.chevronDown),
            label: _allActivity ? 'Show less'.t : 'Show all {n}'.tf({'n': all.length}),
            onPress: () => setState(() => _allActivity = !_allActivity),
          ),
      ],
    );
  }

  /// How it is reached (the local network, Direct, its pass phrase), folded away: set once, rarely looked at again.
  List<Widget> _reachSections(BuildContext context) => [
        PaneSection(children: [
          SettingRow(
            key: const ValueKey('host-reach-more'),
            icon: _icon(Lucide.network),
            label: 'How it\'s reached',
            hint: const Tr('The local network, Direct and its pass phrase.'),
            onPress: () => setState(() => _reach = !_reach),
          ),
        ]),
        if (_reach) ...relayHostMoreSections(context, Net.instance, via: true),
      ];
}

LucideIcon _circleIcon(HostCircleState s) => switch (s) {
      HostCircleState.accepted => Lucide.circleCheck,
      HostCircleState.waiting => Lucide.hourglass,
      HostCircleState.declined => Lucide.circleX,
      HostCircleState.chosen => Lucide.users,
    };

/// A count at a glance: its icon in the pane's hue, the number large, what it is under it, and a bar where it has a
/// limit.
class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.icon, required this.label, required this.value, this.sub, this.part, this.warn = false});
  final LucideIcon icon;
  final String label, value;
  final String? sub;
  final double? part;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final inPane = SettingsPaneScope.maybeOf(context) != null;
    final hue = warn ? t.color('app-warn') : (inPane ? settingsHue(t) : t.color('app-ink'));
    final big = t.fontSize('xl');
    return Semantics(
      label: '$label $value${sub == null ? '' : ', $sub'}',
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.all(t.space(3)),
          decoration: BoxDecoration(
            color: t.color('app-paper-2'),
            borderRadius: BorderRadius.circular(t.radius('lg')),
            border: (t.raw('app-bubble-rim') ?? '').isEmpty ? null : Border.all(color: t.color('glacier-border-subtle'), width: t.len('glacier-hairline')),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: inPane ? settingsHueWash(t) : t.color('app-paper-3'), borderRadius: BorderRadius.circular(t.radius('md'))),
                child: AppIcon(icon, size: 15, color: hue),
              ),
              SizedBox(width: t.space(2)),
              Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2')))),
            ]),
            SizedBox(height: t.space(2)),
            Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, big, weight: 'semibold', height: 1.1).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            // Every tile keeps room for the line under its number and for a bar, so tiles side by side are one height.
            SizedBox(height: t.lenOf('0.15rem')),
            Text(sub ?? ' ', maxLines: 1, overflow: TextOverflow.ellipsis, style: pageText(t, t.fontSize('xs'), color: t.color('app-ink-3'))),
            SizedBox(height: t.space(2)),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: part == null
                    ? null
                    : Stack(children: [
                        Container(color: t.color('app-paper-3')),
                        FractionallySizedBox(widthFactor: part!.clamp(0.0, 1.0), child: Container(color: hue)),
                      ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A health check as a chip: its icon, a word, and a dot (well, waiting, or not); the longer words as its tooltip.
class _Health extends StatelessWidget {
  const _Health({super.key, required this.icon, required this.label, required this.hint, required this.ok, this.warn = false});
  final LucideIcon icon;
  final String label, hint;
  final bool ok, warn;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: '$label: $hint',
      child: ExcludeSemantics(
        child: HoverTip(
          message: hint,
          below: true,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(2)),
            decoration: BoxDecoration(color: t.color('app-paper-3'), borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AppIcon(icon, size: 14, color: t.color('app-ink-2')),
              SizedBox(width: t.space(2)),
              Text(label, style: pageText(t, t.fontSize('sm'), weight: 'medium')),
              SizedBox(width: t.space(2)),
              _Dot(ok: ok, warn: warn),
            ]),
          ),
        ),
      ),
    );
  }
}

/// One kind in a legend: its icon, its name, its size, and where it has one, a short bar of its part.
class _Kind extends StatelessWidget {
  const _Kind({required this.icon, required this.label, required this.value, this.part});
  final LucideIcon icon;
  final String label, value;
  final double? part;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      AppIcon(icon, size: 15, color: t.color('app-ink-2')),
      SizedBox(width: t.space(1)),
      Text(label, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
      SizedBox(width: t.space(2)),
      Text(value, style: pageText(t, t.fontSize('sm'), weight: 'semibold').copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
      if (part != null) ...[
        SizedBox(width: t.space(2)),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            width: 28,
            height: 4,
            child: Stack(children: [
              Container(color: t.color('app-paper-3')),
              FractionallySizedBox(widthFactor: part!.clamp(0.0, 1.0), child: Container(color: t.color('app-ink-2'))),
            ]),
          ),
        ),
      ],
    ]);
  }
}

enum TrafficView { minute, hour, day }

/// A line of the activity log in words: no member's name or address, a circle's name at most.
String activityWords(RelayActivity a) {
  final c = ownWords(a.circle ?? '');
  return switch (a.event) {
    RelayEvent.started => 'Started'.t,
    RelayEvent.paused => 'Paused'.t,
    RelayEvent.capReached => 'Paused live traffic: month\'s cap reached'.t,
    RelayEvent.monthStarted => 'A new month: back to full speed'.t,
    RelayEvent.diskLow => 'Drive nearly full: no new files'.t,
    RelayEvent.diskOk => 'Room on the drive again'.t,
    RelayEvent.limitsChanged => 'Limits changed'.t,
    RelayEvent.circleOn => 'Offered to {circle}'.tf({'circle': c}),
    RelayEvent.circleOff => 'Turned off for {circle}'.tf({'circle': c}),
    RelayEvent.offNetwork => 'Paused: no Wi-Fi or Ethernet'.t,
    RelayEvent.backOnNetwork => 'Back on Wi-Fi or Ethernet'.t,
  };
}

LucideIcon _activityIcon(RelayEvent e) => switch (e) {
      RelayEvent.started => Lucide.play,
      RelayEvent.paused || RelayEvent.offNetwork => Lucide.pause,
      RelayEvent.capReached || RelayEvent.diskLow => Lucide.triangleAlert,
      RelayEvent.monthStarted || RelayEvent.diskOk || RelayEvent.backOnNetwork => Lucide.circleCheck,
      RelayEvent.limitsChanged => Lucide.slidersHorizontal,
      RelayEvent.circleOn || RelayEvent.circleOff => Lucide.users,
    };

String _forWords(Duration d) {
  if (d.inMinutes < 1) return 'less than a minute'.t;
  if (d.inHours < 1) return '{n} min'.tf({'n': d.inMinutes});
  if (d.inDays < 1) return '{h} h {m} min'.tf({'h': d.inHours, 'm': d.inMinutes % 60});
  return '{n} days'.tf({'n': d.inDays});
}

String _dayWords(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _whenWords(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inMinutes < 1) return 'now'.t;
  if (d.inHours < 1) return '{n} min ago'.tf({'n': d.inMinutes});
  if (d.inDays < 1) return '{n} h ago'.tf({'n': d.inHours});
  return _dayWords(at);
}

/// A line's key under a chart: a short stroke in its colour, and its name.
class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 14, height: 2.5, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
      SizedBox(width: t.space(1)),
      Text(label, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2'))),
    ]);
  }
}

/// How a circle stands with the relay, as a pill.
class _StatePill extends StatelessWidget {
  const _StatePill({required this.state});
  final HostCircleState state;

  @override
  Widget build(BuildContext context) {
    final (words, tone) = switch (state) {
      HostCircleState.chosen => ('Not offered yet', GlacierPillTone.neutral),
      HostCircleState.waiting => ('Waiting', GlacierPillTone.warning),
      HostCircleState.accepted => ('Accepted', GlacierPillTone.success),
      HostCircleState.declined => ('Declined', GlacierPillTone.danger),
    };
    return GlacierPill(tone: tone, size: GlacierPillSize.sm, child: Text(words.t));
  }
}

/// A dot for a health row: well, waiting, or not.
class _Dot extends StatelessWidget {
  const _Dot({required this.ok, this.warn = false});
  final bool ok, warn;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = ok ? t.color('app-online') : (warn ? t.color('app-warn') : t.color('app-ink-4'));
    return Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
  }
}

/// Up and down over time: [series] oldest first, each a step of [stepSecs] seconds, drawn in [slots] places so a relay
/// just started fills from the end. Up is a filled line in ink, down a line in a quieter ink. Time runs the way a line
/// is read (right to left in a language written so).
class TrafficChart extends StatelessWidget {
  const TrafficChart({super.key, required this.series, required this.stepSecs, required this.slots});
  final List<(int, int)> series;
  final int stepSecs, slots;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final most = series.fold<int>(0, (m, v) => math.max(m, math.max(v.$1, v.$2)));
    final top = most == 0 ? 0 : (most / stepSecs).ceil();
    final label = t.fontSize('xs');
    return Semantics(
      label: 'Traffic over time'.t,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: CustomPaint(
            painter: _ChartPainter(
              series: series,
              slots: slots,
              up: t.color('app-ink'),
              down: t.color('app-ink-3'),
              grid: t.color('app-rule'),
              rtl: Directionality.of(context) == TextDirection.rtl,
            ),
          ),
        ),
        SizedBox(height: t.space(1)),
        Row(children: [
          Text(top == 0 ? 'Quiet'.t : 'Top {rate}'.tf({'rate': rateWords(top)}), style: pageText(t, label, color: t.color('app-ink-3'))),
          const Spacer(),
          Text('now'.t, style: pageText(t, label, color: t.color('app-ink-3'))),
        ]),
      ]),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({required this.series, required this.slots, required this.up, required this.down, required this.grid, required this.rtl});
  final List<(int, int)> series;
  final int slots;
  final Color up, down, grid;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final rule = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = (size.height - 1) * i / 3 + 0.5;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }
    if (series.isEmpty) return;
    final most = series.fold<int>(1, (m, v) => math.max(m, math.max(v.$1, v.$2)));
    final n = math.max(2, slots);
    double x(int i) {
      // The last of the series at the end, each before it a slot earlier.
      final slot = n - series.length + i;
      final f = slot / (n - 1);
      return (rtl ? 1 - f : f) * size.width;
    }

    double y(int v) => size.height - (v / most) * (size.height - 2) - 1;
    Path line(int Function((int, int)) of) {
      final p = Path();
      for (var i = 0; i < series.length; i++) {
        final pt = Offset(x(i), y(of(series[i])));
        i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      return p;
    }

    final upLine = line((v) => v.$1);
    final fill = Path.from(upLine)
      ..lineTo(x(series.length - 1), size.height)
      ..lineTo(x(0), size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = up.withValues(alpha: 0.12));
    canvas.drawPath(
      upLine,
      Paint()
        ..color = up
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.75
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      line((v) => v.$2),
      Paint()
        ..color = down
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ChartPainter old) => !identical(old.series, series) || old.up != up || old.rtl != rtl || old.slots != slots;
}

/// A circle's room hash, short, for a row's key.
String _short(String room) => room.length > 8 ? room.substring(0, 8) : room;

/// The host's choice to let its circles reach this device directly, seeing its IP address, while Uplink's relays are
/// down (docs/CIRCLE_RELAYS.md, `direct`): off unless turned on, kept in limits.json, in the wizard's Circles step and
/// on the dashboard.
Widget directWhenDownRow(bool on, ValueChanged<bool> onChanged) => SettingRow(
      key: const ValueKey('host-direct-when-down'),
      icon: const AppIcon(Lucide.eye, size: 18),
      label: 'Let my circles reach me directly if Uplink\'s relays are down (they\'ll see my IP address)',
      hint: const Tr('Only while Uplink\'s relays are down, and only members who say yes. It can\'t work behind CGNAT, as on most mobile networks and some home connections.'),
      control: GlacierSwitch(checked: on, ariaLabel: 'Let my circles reach me directly if Uplink\'s relays are down (they\'ll see my IP address)'.t, onCheckedChange: onChanged),
    );
