part of 'profile_bubble.dart';

/// What the island holds between your face and Settings.
enum _Holds { nothing, me, call, said }

/// The island: your profile at the sidebar's foot as one capsule that grows out of your face (Matt, 2026-12-11: "I
/// like the "from your face" version with the settings cog included to the right", of six ways drawn for him; before
/// it, from 2026-12-10, a frame across the whole foot with your name on it). At rest it is your face, with how you are
/// shown on it, your name, and Settings at its right, no wider than the three. The name is there as long as the island
/// holds nothing else: on the nameplate you wear (Matt, the same day: "the nameplate should show when there is nothing
/// else on the card"), plain where you wear none ("Show plain name"). It grows across the list's foot, between the face
/// and Settings, for as long as it has something to hold, and draws back after:
///
/// - **pressed**, your status to write in place and the four ways of being shown, your card hung above it (which
///   leaves those two out there: [_Peek.island]);
/// - **in a call** that is not on the screen, the call: its name, its clock, who is talking, Mute and Leave
///   (lib/ui/voice_screen.dart's CallBanner in its island form; until now a bar of its own above the panel);
/// - **a message that just came** ([IslandNotices]), who wrote and their newest line for [saidFor]; pressed, its
///   conversation opens.
///
/// Pressed comes before the call, and the call before a message: Mute and Leave are never taken away by one. Not
/// under the bevelled chrome, which keeps its square panel ([ProfilePanel]).
class _Island extends StatefulWidget {
  const _Island({required this.onOpenProfile, required this.settings, required this.settingsShown, required this.onSettings, this.call});
  final VoidCallback onOpenProfile;
  final NavItem settings;
  final bool settingsShown;
  final VoidCallback onSettings;

  /// The call you are in, drawn for the island; null while it is on the screen itself, or under a page.
  final Widget? call;

  /// How long a message that came is said.
  static const saidFor = Duration(seconds: 6);

  @override
  State<_Island> createState() => _IslandState();
}

class _IslandState extends State<_Island> with SingleTickerProviderStateMixin {
  bool _open = false;

  /// Something of the card's own is open over it (the badges to choose from): a press there is not a press outside
  /// the card.
  final _held = ValueNotifier(false);

  late final _status = TextEditingController(text: Me.instance.status);
  final _statusFocus = FocusNode(debugLabel: 'island-status');

  /// How far it has grown: nothing at rest, 1 across the foot. It runs only while the island grows or draws back.
  late final AnimationController _grow = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  late final Animation<double> _grown = CurvedAnimation(parent: _grow, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);

  /// What it holds, and what it last held: drawn until it has drawn back.
  _Holds _shown = _Holds.nothing;

  /// The message being said, whoever is in its conversation once that is read, and when it stops being said.
  /// [_saidDrawn] is that message for as long as it is drawn: still there, fading, while the island draws back.
  IslandNotice? _said;
  IslandNotice? _saidDrawn;
  List<Person>? _saidPeople;
  Timer? _saidTimer;

  /// The conversation open in the pane as last built: a message in it is on the screen already.
  int? _openThread;

  bool get _calling => widget.call != null && Voice.instance.session != null && !CallFloat.instance.shown;

  _Holds get _now => _open ? _Holds.me : (_calling ? _Holds.call : (_said != null ? _Holds.said : _Holds.nothing));

  @override
  void initState() {
    super.initState();
    Voice.instance.shape.addListener(_sync);
    CallFloat.instance.addListener(_sync);
    IslandNotices.latest.addListener(_onSaid);
    Me.instance.addListener(_onMe);
    _grow.addStatusListener(_onGrown);
    final now = _now;
    if (now != _Holds.nothing) {
      _shown = now;
      _grow.value = 1;
    }
  }

  @override
  void didUpdateWidget(_Island old) {
    super.didUpdateWidget(old);
    if ((old.call == null) != (widget.call == null)) _sync();
  }

  @override
  void dispose() {
    Voice.instance.shape.removeListener(_sync);
    CallFloat.instance.removeListener(_sync);
    IslandNotices.latest.removeListener(_onSaid);
    Me.instance.removeListener(_onMe);
    _saidTimer?.cancel();
    _grow.dispose();
    _held.dispose();
    _status.dispose();
    _statusFocus.dispose();
    super.dispose();
  }

  /// Grows for what there is to hold, or draws back. What it held stays drawn until it has.
  void _sync() {
    if (!mounted) return;
    final now = _now;
    setState(() {
      if (now != _Holds.nothing) _shown = now;
    });
    if (now == _Holds.nothing) {
      _grow.reverse();
    } else {
      _grow.forward();
    }
  }

  /// Drawn back: what it held is let go of. Grown: so is the name it has grown over, which is not kept drawn (and
  /// moving, where its nameplate or effect does) under a call.
  void _onGrown(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.dismissed) {
      setState(() {
        _shown = _Holds.nothing;
        _saidDrawn = null;
      });
    } else if (status == AnimationStatus.completed) {
      setState(() {});
    }
  }

  /// Your status changed somewhere else (the whole profile, another device): the field follows, unless it is being
  /// written in.
  void _onMe() {
    if (!_statusFocus.hasFocus && _status.text != Me.instance.status) _status.text = Me.instance.status;
  }

  void _set(bool open) {
    if (!open && _held.value) return;
    if (!mounted || open == _open) return;
    if (!open) _saveStatus();
    _open = open;
    _sync();
  }

  /// Keeps the status written, and tells friends; nothing where it is as it was. Asked at Enter, as the field is left
  /// and as the island draws back.
  void _saveStatus() {
    final me = Me.instance;
    final words = _status.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (words == me.status) return;
    me.setProfile(status: words);
    Buddies.instance.shareProfile();
  }

  /// A message came: said for [_Island.saidFor], unless its conversation is the one open.
  void _onSaid() {
    final said = IslandNotices.latest.value;
    if (said == null || !mounted || said.thread == _openThread) return;
    _saidTimer?.cancel();
    _said = said;
    _saidDrawn = said;
    _saidPeople = said.people;
    _saidTimer = Timer(_Island.saidFor, () {
      _said = null;
      _sync();
    });
    // Whoever is in it, for their face, where the notice did not say; their letter until then, and where they can't
    // be read.
    if (said.people == null) {
      unawaited(Sms.instance.people(said.thread).then((people) {
        if (mounted && identical(_said, said)) setState(() => _saidPeople = people);
      }).catchError((_) {}));
    }
    _sync();
  }

  /// The message said was pressed: its conversation opens, and the island draws back.
  Future<void> _openSaid() async {
    final said = _said;
    if (said == null) return;
    final shell = AppShell.maybeOf(context);
    _saidTimer?.cancel();
    _said = null;
    _sync();
    try {
      final people = _saidPeople ?? await Sms.instance.people(said.thread);
      if (shell == null || !shell.mounted) return;
      shell.home();
      shell.openThread(said.thread, people);
    } catch (_) {
      // A conversation that is no more (deleted since): nothing opens.
    }
  }

  /// Your face, with how you are shown at its corner: ringed in ink while your card or the profile is open, in the
  /// call's green while the island holds a call.
  Widget _face(Tokens t, PressState state, Me me, String mode) {
    final size = ProfilePanel.faceOf(t);
    final mark = Avatar.dotOnProfile(size);
    final lit = _open || profileEditorOpen.value;
    final calling = !lit && _calling;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        GlacierFocusRing(
          visible: state.focused,
          offset: 3,
          color: t.color('app-ink'),
          child: AnimatedScale(
            scale: state.pressed ? 0.94 : 1,
            duration: t.duration('glacier-duration-fast'),
            curve: t.curve('glacier-ease-out'),
            child: Container(
              foregroundDecoration: lit || calling ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: lit ? t.color('app-ink') : t.online, width: 2)) : null,
              // Its letter, where there is no picture, on a disc a step off the island's own tone, so it reads.
              child: ProfileFace(key: const ValueKey('profile-bubble-face'), name: me.shownName, picture: me.pictureOwn, size: size, ground: t.color('app-paper-3')),
            ),
          ),
        ),
        PositionedDirectional(end: Avatar.dotAt(size, mark), bottom: Avatar.dotAt(size, mark), child: ModeMark(key: ValueKey('profile-bubble-mode-$mode'), mode: mode, size: mark)),
      ]),
    );
  }

  /// Your name, a step after your face: what the island shows while it holds nothing else. On the nameplate you wear
  /// (lib/ui/name_tags.dart), drawn crisp on the island's own tone, a step clear of its top and foot, and made smaller
  /// to fit [room], never cut, as it was on the frame the island replaced; plain where you wear none, in your name
  /// effect, and cut short where the foot has no room for all of it.
  ///
  /// It stands still unless [moving], which is the pointer over your face and name, or the keyboard on them: it is on
  /// every screen, and a nameplate that moves redraws itself and the window thirty times a second for as long as it
  /// is shown (lib/ui/ion_name.dart; Matt, 2026-12-11: "Still until you point at it"). A phone has no pointer, so
  /// there it is still at the foot; on your card, your profile and in chats it moves as before.
  Widget _name(Tokens t, Me me, double room, double gap, {required bool moving}) {
    final name = me.shownName.isEmpty ? 'You'.t : me.shownName;
    return Padding(
      padding: EdgeInsetsDirectional.only(start: gap),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: room),
        child: MovesOnlyWhen(
          moving: moving,
          child: nameplateStyle(me.cosmetics.nameplate) != null
            ? SizedBox(
                key: const ValueKey('island-plate'),
                height: ProfilePanel.heightOf(t) - t.space(1) * 2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: NameTag(name, key: ValueKey('island-plate-${me.cosmetics.nameplate}'), id: me.cosmetics.nameplate, style: pageText(t, t.fontSize('sm'), weight: 'bold')),
                ),
              )
            : NameEffectText(name, key: const ValueKey('island-name'), id: me.cosmetics.name, style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'), height: 1.25)),
        ),
      ),
    );
  }

  /// Pressed: your status, written where it is read, and the four ways of being shown, the one chosen ringed.
  Widget _me(Tokens t, Me me, String mode, double room) {
    // A list dragged narrow: smaller marks, so the status keeps room to be read.
    final dot = room < t.lenOf('14rem') ? 22.0 : 26.0;
    return Row(key: const ValueKey('island-me'), children: [
      Expanded(
        child: GlacierInput(
          key: const ValueKey('island-status'),
          controller: _status,
          focusNode: _statusFocus,
          placeholder: 'What are you up to?'.t,
          ariaLabel: 'Status',
          size: GlacierFieldSize.sm,
          maxLength: Me.statusMost,
          onSubmitted: (_) => _saveStatus(),
          onBlur: _saveStatus,
        ),
      ),
      SizedBox(width: t.space(1)),
      for (final (id, label) in profileModes)
        HoverTip(
          message: label,
          child: GlacierPressable(
            key: ValueKey('island-mode-$id'),
            onPressed: () => me.setPresenceMode(id),
            semanticLabel: label,
            selected: id == mode,
            builder: (context, state) => GlacierFocusRing(
              visible: state.focused,
              child: Container(
                width: dot,
                height: dot,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: id == mode ? t.color('app-paper-3') : (state.hovered || state.pressed ? t.color('app-ink').withValues(alpha: 0.06) : null),
                  border: id == mode ? Border.all(color: t.color('app-ink-3'), width: 1.5) : null,
                ),
                child: ModeMark(mode: id, size: 12),
              ),
            ),
          ),
        ),
    ]);
  }

  /// A message that just came: whose it is and its newest line, as one thing to press.
  Widget _saidRow(Tokens t, IslandNotice said) {
    const face = 28.0;
    final people = _saidPeople;
    return GlacierPressable(
      key: const ValueKey('island-said'),
      onPressed: () => unawaited(_openSaid()),
      semanticLabel: '${said.who}: ${said.said}. Open the conversation.',
      builder: (context, state) => GlacierFocusRing(
        visible: state.focused,
        child: Opacity(
          opacity: state.pressed ? 0.7 : 1,
          child: Row(children: [
            // Their face as the list draws it; by their name alone until whoever is in the conversation is read.
            Avatar(people: people == null || people.isEmpty ? [Person(address: '', name: said.who)] : people, size: face, presence: false),
            SizedBox(width: t.space(2)),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: said.who, style: pageText(t, t.fontSize('sm'), weight: 'bold', color: t.color('app-ink'))),
                  const TextSpan(text: '  '),
                  TextSpan(text: said.said.replaceAll('\n', ' ')),
                ]),
                key: const ValueKey('island-said-words'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: pageText(t, t.fontSize('sm'), color: t.color('app-ink-2')),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    _openThread = AppShell.threadOf(context);
    final screen = MediaQuery.sizeOf(context);
    final h = ProfilePanel.heightOf(t), face = ProfilePanel.faceOf(t);
    // The face a step in from the capsule's start, top and foot; Settings centred in its round end.
    final ring = t.len('app-rail-ring') - t.space(1);
    final gap = t.space(2);
    final line = t.len('app-line');
    final pad = (h - face) / 2 - line;
    final endPad = (h - ring) / 2 - line;
    // The island's own edge is inside its width.
    final rest = pad + face + gap + ring + endPad + line * 2;
    // As wide as Discord's, less where the window has no room beside the rail.
    final cardW = math.max(t.lenOf('15rem'), math.min(t.lenOf('20rem'), screen.width - NavRail.width(t) - t.space(6)));
    return ListenableBuilder(
      listenable: Listenable.merge([Me.instance, profileEditorOpen]),
      builder: (context, _) {
        final me = Me.instance;
        final mode = me.presenceMode;
        return Semantics(
          container: true,
          explicitChildNodes: true,
          child: LayoutBuilder(builder: (context, box) {
            final full = math.max(rest, box.maxWidth);
            // What it holds is laid out at the width it will have, and shown as the island grows over it.
            final room = math.max(0.0, full - rest - gap);
            final held = switch (_shown) {
              _Holds.nothing => null,
              _Holds.me => _me(t, me, mode, room),
              _Holds.call => widget.call ?? const SizedBox.shrink(),
              _Holds.said => _saidDrawn == null ? const SizedBox.shrink() : _saidRow(t, _saidDrawn!),
            };
            // Your name, on the nameplate you wear or plain: what the island shows while it holds nothing else, and
            // until it has grown over it.
            final name = _grow.isCompleted ? null : _name(t, me, room, gap, moving: false);
            // Between your face and Settings while the island grows, has grown or draws back: your name drawn out,
            // a step at a time, as what the island holds is drawn in, laid out at the width it will have. Each is
            // known by its key, so what the island holds is the same thing (a call's beat, a status being written)
            // when the name before it is let go of.
            final between = held == null
                ? null
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    if (name != null)
                      SizeTransition(key: const ValueKey('island-name-out'), axis: Axis.horizontal, alignment: AlignmentDirectional.centerStart, sizeFactor: ReverseAnimation(_grown), child: FadeTransition(opacity: ReverseAnimation(_grown), child: name)),
                    SizeTransition(
                      key: const ValueKey('island-held-in'),
                      axis: Axis.horizontal,
                      alignment: AlignmentDirectional.centerStart,
                      sizeFactor: _grown,
                      child: SizedBox(
                        width: room + gap,
                        child: Padding(
                          padding: EdgeInsetsDirectional.only(start: gap),
                          child: FadeTransition(
                            opacity: _grown,
                            child: AnimatedSwitcher(
                              duration: t.duration('glacier-duration-fast'),
                              child: KeyedSubtree(key: ValueKey(_shown), child: held),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]);
            final row = Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: pad),
              GlacierPopover(
                open: _open,
                onOpenChange: _set,
                placement: Placement.topStart,
                ariaLabel: 'Your profile',
                minWidth: cardW,
                maxWidth: cardW,
                padding: EdgeInsets.zero,
                // Your face opens it, and your name with it, one thing to press. What the island holds beside
                // the face is part of what the card hangs from, so a press there (the status, a way of being shown)
                // is not a press outside the card.
                trigger: (context, trigger) => Row(mainAxisSize: MainAxisSize.min, children: [
                  GlacierPressable(
                    key: const ValueKey('rail-profile'),
                    onPressed: trigger.toggle,
                    semanticLabel: 'Your profile, ${profileModeLabel(mode)}',
                    // At rest a nameplate is as it draws itself, past its own box where it does: nothing cuts it.
                    builder: (context, state) => Row(mainAxisSize: MainAxisSize.min, children: [
                      _face(t, state, me, mode),
                      if (between == null && name != null) _name(t, me, room, gap, moving: state.hovered || state.focused),
                    ]),
                  ),
                  ?between,
                ]),
                  child: _open
                      // Your frame round the card (lib/ui/cosmetics_ui.dart), where you wear one: out past it, never cut.
                      ? CardFrame(
                          id: me.cosmetics.frame,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: math.max(t.lenOf('12rem'), screen.height - t.space(8))),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(t.radius('lg')),
                              child: SingleChildScrollView(
                                child: _Peek(
                                  host: context,
                                  held: _held,
                                  island: true,
                                  close: () => _set(false),
                                  openProfile: () {
                                    _set(false);
                                    widget.onOpenProfile();
                                  },
                                ),
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
              ),
              SizedBox(width: gap),
              // Settings: the rail's ring as it was, its count and its menu with it, round at the island's end.
              SizedBox(
                width: ring,
                child: Center(child: NavRing(key: const ValueKey('rail-settings'), item: widget.settings, shown: widget.settingsShown, onPressed: widget.onSettings, onPanel: true)),
              ),
              SizedBox(width: endPad),
            ]);
            final island = Container(
              key: const ValueKey('profile-panel'),
              height: h,
              decoration: BoxDecoration(
                color: t.color('app-paper-2'),
                borderRadius: BorderRadius.circular(h / 2),
                border: Border.all(color: t.color('app-rule'), width: line),
                boxShadow: [BoxShadow(color: const Color(0xFF000000).withValues(alpha: 0.18), blurRadius: 16, offset: const Offset(0, 4))],
              ),
              child: row,
            );
            // As wide as what is in it: your face and Settings, your name between them, and what it grows for.
            return Align(alignment: AlignmentDirectional.centerStart, child: island);
          }),
        );
      },
    );
  }
}
