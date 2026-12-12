/// The line a call says its headset is in call mode in, under what the call is waiting for (lib/ui/connecting_banner.dart):
/// a Bluetooth headset playing everything at a call's quality while its microphone is in use, with one press to make
/// this computer's own microphone the system's, which the call follows, and leave the headset to play as it should
/// (lib/voice/headset_note.dart has when, and why). Nothing at all where there is nothing to say, so it can stand
/// wherever a call is drawn.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../art/app_icon.dart';
import '../art/lucide.g.dart';
import '../art/lucide_more.dart';
import '../backgrounds.dart' show lookCorner, strongFill;
import '../kit/settings_type.dart';
import '../l10n/words.dart';
import '../voice/channels.dart';
import '../voice/headset_note.dart';
import '../voice/rtc.dart';
import 'common.dart';
import 'dialup/bevel.dart' show isBevelChrome;

class HeadsetLine extends StatefulWidget {
  const HeadsetLine({super.key, this.padding = EdgeInsets.zero, this.voice});

  /// Room round it while it shows (none is kept while it doesn't).
  final EdgeInsets padding;

  /// Given for a test; the app's own otherwise.
  final Voice? voice;

  @override
  State<HeadsetLine> createState() => _HeadsetLineState();
}

class _HeadsetLineState extends State<HeadsetLine> {
  Voice get _voice => widget.voice ?? Voice.instance;
  RtcMedia? _media;
  Timer? _again;
  HeadsetOffer? _offer;
  bool _looking = false, _lookAgain = false, _switching = false;

  @override
  void initState() {
    super.initState();
    _voice.shape.addListener(_follow);
    _follow();
  }

  @override
  void dispose() {
    _voice.shape.removeListener(_follow);
    _media?.speaker.removeListener(_look);
    _again?.cancel();
    super.dispose();
  }

  /// The call and its sound are other objects from one call to the next: what is looked at follows them. Looked at
  /// again whenever Voice says something changed (a microphone chosen), and every [HeadsetNote.lookEvery] while there
  /// is a call this device can tell of.
  void _follow() {
    final m = HeadsetNote.here && _voice.session != null ? _voice.media : null;
    if (!identical(m, _media)) {
      _media?.speaker.removeListener(_look);
      _media = m?..speaker.addListener(_look);
      _again?.cancel();
      _again = m == null ? null : Timer.periodic(HeadsetNote.lookEvery, (_) => _look());
    }
    _look();
  }

  Future<void> _look() async {
    if (_looking) {
      _lookAgain = true;
      return;
    }
    _looking = true;
    try {
      do {
        _lookAgain = false;
        final m = _media;
        final offer = m == null ? null : await HeadsetNote.look(m, app: _voice.app);
        if (!mounted) return;
        // A look begun before the call ended, or before it changed, says nothing of the call there is now.
        if (offer != _offer && identical(m, _media)) setState(() => _offer = offer);
      } while (_lookAgain);
    } finally {
      _looking = false;
    }
  }

  Future<void> _use(HeadsetOffer o) async {
    if (_switching) return;
    setState(() => _switching = true);
    try {
      await HeadsetNote.use(o.mic);
      if (!mounted) return;
      setState(() => _offer = null);
      toast(context, 'Your Mac now uses its own microphone. Change it back in System Settings › Sound.'.t);
    } catch (e) {
      if (mounted) toast(context, 'The microphone couldn\'t be opened: $e', tone: GlacierToastTone.danger);
    } finally {
      if (mounted) setState(() => _switching = false);
      unawaited(_look());
    }
  }

  void _putAway(HeadsetOffer o) {
    final app = _voice.app;
    if (app != null) HeadsetNote.putAwayFor(app, o.headset);
    setState(() => _offer = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final o = _offer;
    final line = o == null
        ? const SizedBox(key: ValueKey('headset-note-none'), width: double.infinity)
        : Padding(
            key: const ValueKey('headset-note'),
            padding: widget.padding,
            child: _Card(busy: _switching, onUse: () => unawaited(_use(o)), onPutAway: () => _putAway(o)),
          );
    // It comes and goes by growing and fading, as the line above it does.
    return AnimatedSize(
      duration: t.reducedMotion ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: t.reducedMotion ? Duration.zero : const Duration(milliseconds: 180),
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
        child: line,
      ),
    );
  }
}

/// The words, the press to use this computer's microphone, and a cross that puts it away for this headset.
class _Card extends StatelessWidget {
  const _Card({required this.busy, required this.onUse, required this.onPutAway});
  final bool busy;
  final VoidCallback onUse, onPutAway;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (fill, words) = strongFill(t);
    final use = 'Use this computer\'s microphone'.t;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(t.space(3), t.space(3), t.space(1), t.space(3)),
      decoration: BoxDecoration(
        color: t.color('app-paper-2'),
        borderRadius: BorderRadius.circular(isBevelChrome(t) ? 0 : lookCorner(t, '0.75rem')),
        border: Border.all(color: t.color('app-rule')),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: AppIcon(LucideMore.headphones, size: 16, wash: false, color: t.color('app-ink-2'))),
        SizedBox(width: t.space(2)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Your Bluetooth headset plays everything at a call\'s quality while its microphone is in use.'.t, style: pageText(t, t.fontSize('sm'), color: t.color('app-ink'))),
            SizedBox(height: t.space(2)),
            GlacierPressable(
              key: const ValueKey('headset-note-use'),
              onPressed: busy ? null : onUse,
              semanticLabel: use,
              builder: (context, state) => Container(
                padding: EdgeInsets.symmetric(horizontal: t.space(3), vertical: t.space(1) + 2),
                decoration: BoxDecoration(color: fill.withValues(alpha: state.pressed || busy ? 0.85 : 1), borderRadius: BorderRadius.circular(t.radius('full'))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (busy) const SizedBox.square(dimension: 14, child: GhostSpinner(size: 12)) else AppIcon(Lucide.mic, size: 14, wash: false, color: words),
                  SizedBox(width: t.space(2)),
                  Flexible(child: Text(use, style: pageText(t, t.fontSize('sm'), weight: 'semibold', color: words))),
                ]),
              ),
            ),
          ]),
        ),
        IconTap(key: const ValueKey('headset-note-away'), icon: Lucide.x, label: 'Dismiss', size: 16, box: t.lenOf('2rem'), onPressed: onPutAway),
      ]),
    );
  }
}
