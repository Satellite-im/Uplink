// The rail's moving and its folders (Matt, 2026-12-10: "I'd like to be able to tap hold and drag (or click and drag)
// servers and circles to re organize them in the navigation rail, additionally I'd like to be able to create folders to
// place them in and out of like discord does"). The order itself is lib/ui/rail_order.dart's.
part of 'nav_rail.dart';

/// A circle or a workspace as the folders and the drags see it: its name, face, whether it is open, and its counts.
class _Thing {
  const _Thing({required this.name, required this.open, required this.menu, this.circle, this.workspace});
  final String name;
  final bool open;
  final VoidCallback menu;
  final Circle? circle;
  final RailWorkspace? workspace;

  /// As they are now: a circle's change with every message in it, and the rail isn't made again for one.
  int get unread => circle == null ? workspace!.unread : Circles.instance.unread(circle!);
  int get mentions => circle == null ? workspace!.mentions : Circles.instance.mentions(circle!);
}

/// A thing's face alone: a circle's round, a workspace's rounded square.
class _ThingFace extends StatelessWidget {
  const _ThingFace({required this.thing, required this.size});
  final _Thing thing;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = thing.circle;
    return c != null ? CircleFace.of(c, size: size, ringed: false) : WorkspaceFace(workspace: thing.workspace!.workspace, size: size);
  }
}

/// What is being moved on the rail: a thing's key, or a folder's id.
@immutable
class RailDrag {
  const RailDrag(this.id, {this.folder = false});
  final String id;
  final bool folder;
}

/// Where something dropped on a place on the rail goes: above it, onto it (a folder of the two, or into the folder),
/// or below it.
enum _Zone { before, onto, after }

/// A place on the rail that can be taken and moved, and dropped on: a thing, a folder's head, or the places at the end.
///
/// A mouse takes it once it has moved a little, so a click is still a click; a finger takes it once it has been held
/// a moment, so a finger drawn along the rail still scrolls it, and one held and lifted without moving brings up the
/// menu, as a long press did before. Dropped on another, a line says above or below; over the middle of a thing not in
/// a folder, a rounded square round it says a folder of the two will be made (Discord's way), and over a folder's,
/// that it goes in. Only up and down count, so it is the same drawn right to left.
///
/// A keyboard moves it too, Alt and an arrow up or down, and a screen reader by its actions: Move up, Move down, and
/// Move out of folder for one in a folder.
class _RailEntry extends StatefulWidget {
  const _RailEntry({
    super.key,
    required this.id,
    required this.child,
    required this.feedback,
    required this.onDrop,
    required this.onMove,
    required this.onMenu,
    this.inFolder,
    this.isFolder = false,
    this.onTakeOut,
    this.end = false,
  });
  final String id;
  final Widget child;
  final Widget feedback;
  final void Function(RailDrag d, _Zone z) onDrop;
  final ValueChanged<int> onMove;
  final VoidCallback onMenu;

  /// The folder it is in, or null.
  final String? inFolder;
  final bool isFolder;
  final VoidCallback? onTakeOut;

  /// The places at the rail's end (Contacts, My files, the plus): dropped on, not taken.
  final bool end;

  @override
  State<_RailEntry> createState() => _RailEntryState();
}

class _RailEntryState extends State<_RailEntry> {
  _Zone? _zone;

  /// How far the finger has gone since it took this, to tell a hold-and-lift (the menu) from a move.
  double _moved = 0;

  bool _takes(RailDrag d) {
    if (d.id == widget.id) return false;
    if (widget.end) return true;
    // No folder in a folder.
    return !(d.folder && widget.inFolder != null);
  }

  _Zone? _zoneAt(RailDrag d, Offset global) {
    if (!_takes(d)) return null;
    if (widget.end) return _Zone.after;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final y = box.globalToLocal(global).dy / box.size.height;
    if (d.folder || widget.inFolder != null) return y < 0.5 ? _Zone.before : _Zone.after;
    return y < 0.28 ? _Zone.before : (y > 0.72 ? _Zone.after : _Zone.onto);
  }

  Widget _draggable({required bool mouse, required Widget child, required Widget feedback}) => _RailDraggable(
    mouse: mouse,
    data: RailDrag(widget.id, folder: widget.isFolder),
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: feedback,
    childWhenDragging: Opacity(opacity: 0.35, child: child),
    onDragStarted: () => _moved = 0,
    onDragUpdate: (d) => _moved += d.delta.distance,
    onDraggableCanceled: (_, _) {
      if (!mouse && _moved < 8) widget.onMenu();
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ring = t.len('app-rail-ring');
    final side = ring + (_CircleRing.gap + _CircleRing.halo) * 2;
    final ink = t.color('app-ink');
    final target = DragTarget<RailDrag>(
      onWillAcceptWithDetails: (d) => _takes(d.data),
      onMove: (d) {
        final z = _zoneAt(d.data, d.offset);
        if (z != _zone) setState(() => _zone = z);
      },
      onLeave: (_) => setState(() => _zone = null),
      onAcceptWithDetails: (d) {
        final z = _zoneAt(d.data, d.offset);
        setState(() => _zone = null);
        if (z != null) widget.onDrop(d.data, z);
      },
      builder: (context, candidates, _) {
        final z = candidates.isEmpty ? null : _zone;
        final line = Container(
          width: ring * 0.8,
          height: 3,
          decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(1.5)),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            widget.child,
            if (z == _Zone.onto)
              Positioned.fill(
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      key: const ValueKey('rail-drop-onto'),
                      width: side,
                      height: side,
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.12),
                        border: Border.all(color: ink, width: 2),
                        borderRadius: BorderRadius.circular(side * 0.3),
                      ),
                    ),
                  ),
                ),
              ),
            if (z == _Zone.before || z == _Zone.after)
              Positioned(
                left: 0,
                right: 0,
                // At the end's head: what is dropped there goes after the last circle, above Contacts and the plus.
                top: z == _Zone.before || widget.end ? -2 : null,
                bottom: z == _Zone.after && !widget.end ? 0 : null,
                child: IgnorePointer(
                  child: Center(
                    child: KeyedSubtree(key: const ValueKey('rail-drop-line'), child: line),
                  ),
                ),
              ),
          ],
        );
      },
    );
    if (widget.end) return target;
    // The face under the pointer's middle, as it was taken, a soft shadow under it.
    final feedback = Transform.translate(
      offset: Offset(-ring / 2, -ring / 2),
      child: IgnorePointer(
        child: Container(
          key: const ValueKey('rail-drag-face'),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ring * 0.3),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 4))],
          ),
          child: widget.feedback,
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () => widget.onMove(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () => widget.onMove(1),
      },
      // One node with the thing's own name and press, so a screen reader offers its moves where it reads it.
      child: MergeSemantics(
        child: Semantics(
          onLongPress: widget.onMenu,
          customSemanticsActions: {
            CustomSemanticsAction(label: 'Move up'.t): () => widget.onMove(-1),
            CustomSemanticsAction(label: 'Move down'.t): () => widget.onMove(1),
            if (widget.onTakeOut != null) CustomSemanticsAction(label: 'Move out of folder'.t): widget.onTakeOut!,
          },
          child: _draggable(
            mouse: false,
            feedback: feedback,
            child: _draggable(mouse: true, feedback: feedback, child: target),
          ),
        ),
      ),
    );
  }
}

/// A [Draggable] for one kind of pointer: a mouse's, once it has moved a little (a click is still a click), or a
/// finger's or a pen's, once it has been held a moment (a finger drawn along the rail still scrolls it).
class _RailDraggable extends Draggable<RailDrag> {
  const _RailDraggable({
    required this.mouse,
    super.data,
    required super.feedback,
    super.dragAnchorStrategy,
    super.childWhenDragging,
    super.onDragStarted,
    super.onDragUpdate,
    super.onDraggableCanceled,
    required super.child,
  });
  final bool mouse;

  @override
  MultiDragGestureRecognizer createRecognizer(GestureMultiDragStartCallback onStart) {
    if (mouse) return ImmediateMultiDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.mouse})..onStart = onStart;
    return DelayedMultiDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.invertedStylus})
      ..onStart = (position) {
        unawaited(HapticFeedback.selectionClick());
        return onStart(position);
      };
  }
}

/// A folder's colour: one of the circles' hues, or the page's quieter ink where it has none.
Color _folderInk(Tokens t, String hue) => hue.isEmpty ? t.color('app-ink-2') : settingsHue(t.child(attrs: {'hue': hue}));

/// A folder's face: closed, a rounded square of its tint with the faces of its first four things in two rows of two;
/// open, the folder's mark in its colour.
class _FolderFace extends StatelessWidget {
  const _FolderFace({required this.folder, required this.things, required this.open});
  final RailFolder folder;
  final List<_Thing> things;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final ring = t.len('app-rail-ring');
    final ink = _folderInk(t, folder.hue);
    final bevel = isBevelChrome(t);
    final pad = ring * 0.1;
    final small = (ring - pad * 3) / 2;
    Widget cell(int i) => SizedBox.square(
      dimension: small,
      child: i < things.length
          ? KeyedSubtree(
              key: ValueKey('rail-folder-mini-${folder.id}-$i'),
              child: _ThingFace(thing: things[i], size: small),
            )
          : null,
    );
    return Container(
      key: ValueKey('rail-folder-face-${folder.id}'),
      width: ring,
      height: ring,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: bevel ? DialupColors.of(t).chrome : Color.alphaBlend(ink.withValues(alpha: 0.22), t.color('glacier-bg')),
        borderRadius: BorderRadius.circular(bevel ? 0 : ring * 0.3),
        border: bevel ? Border.all(color: DialupColors.of(t).dark) : null,
      ),
      child: open
          ? Center(
              child: AppIcon(Lucide.folder, size: ring * 0.5, color: ink, wash: false),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [cell(0), cell(1)]),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [cell(2), cell(3)]),
              ],
            ),
    );
  }
}

/// A folder on the rail (Matt, 2026-12-10: "create folders to place them in and out of like discord does"): its face,
/// opened and closed by a press, its name (or its things' names) as its tip, its menu by the other button or a held
/// finger lifted. Closed, its count is the sum of its things' (red, of mentions, where any of them names you), and it
/// wears the halo while the circle or workspace open is in it.
class _FolderRing extends StatelessWidget {
  const _FolderRing({super.key, required this.folder, required this.things, required this.onPress, required this.onMenu});
  final RailFolder folder;
  final List<_Thing> things;
  final VoidCallback onPress;
  final VoidCallback onMenu;

  /// The folder's own name, or its things' names where it has none.
  String get name => folder.name.isNotEmpty ? folder.name : things.map((th) => th.name).join(', ');

  int get _unread => things.fold(0, (n, th) => n + th.unread);
  int get _mentions => things.fold(0, (n, th) => n + th.mentions);

  /// Its counts are its own to follow, as a circle's ring's are.
  @override
  Widget build(BuildContext context) => Watched(listenable: Voice.instance, of: () => [_unread, _mentions], builder: _ring);

  Widget _ring(BuildContext context) {
    final t = context.tokens;
    final ring = t.len('app-rail-ring');
    final fast = t.duration('glacier-duration-fast');
    final ease = t.curve('glacier-ease-out');
    const gap = _CircleRing.gap, halo = _CircleRing.halo;
    final side = ring + (gap + halo) * 2;
    final open = folder.open;
    final unread = _unread, mentions = _mentions;
    final holds = !open && things.any((th) => th.open);
    final n = mentions > 0 ? mentions : unread;
    final label = '$name, ${'Folder'.t}${unread > 0 ? ', $unread unread' : ''}${open ? ', open' : ''}';
    return HoverTip(
      message: name,
      beside: true,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onSecondaryTapUp: (_) => onMenu(),
        child: GlacierPressable(
          onPressed: onPress,
          semanticLabel: label,
          builder: (context, state) {
            final ink = _folderInk(t, folder.hue);
            return SizedBox(
              width: NavRail.width(t),
              height: side,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  AnimatedContainer(
                    key: ValueKey('rail-folder-halo-${folder.id}'),
                    duration: fast,
                    curve: ease,
                    width: side,
                    height: side,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(side * 0.3),
                      border: Border.all(
                        color: ink.withValues(alpha: holds ? 1 : (state.hovered ? 0.35 : 0)),
                        width: halo,
                      ),
                    ),
                  ),
                  GlacierFocusRing(
                    visible: state.focused,
                    offset: gap + halo + 2,
                    color: t.color('app-ink'),
                    child: AnimatedScale(
                      scale: state.pressed ? 0.94 : (state.hovered ? 1.05 : 1),
                      duration: fast,
                      curve: ease,
                      child: _FolderFace(folder: folder, things: things, open: open),
                    ),
                  ),
                  // Closed, the sum of its things' counts; open, each of them wears its own.
                  if (!open && n > 0)
                    PositionedDirectional(
                      end: t.space(3) - 6,
                      bottom: 0,
                      child: ExcludeSemantics(
                        child: isBevelChrome(t)
                            ? DialupCount(key: ValueKey('rail-folder-count-${folder.id}'), count: n)
                            : Container(
                                key: ValueKey('rail-folder-count-${folder.id}'),
                                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: mentions > 0 ? t.danger : t.color('app-ink'),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: t.color('glacier-bg'), width: 2),
                                ),
                                child: Text(
                                  n > 99 ? '99+' : '$n',
                                  style: t.textAt(12, weight: 'bold', height: 1.15, color: mentions > 0 ? const Color(0xFFFFFFFF) : t.color('app-paper')),
                                ),
                              ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A folder's menu: its circles all read, a name of its own, a colour, or the folder taken away, its things left on
/// the rail where it was.
void _showRailFolderMenu(BuildContext context, RailOrder order, RailFolder folder, List<_Thing> things) {
  final circles = [for (final th in things) ?th.circle];
  showChoices(
    context,
    title: folder.name.isNotEmpty ? folder.name : 'Folder'.t,
    choices: [
      if (circles.isNotEmpty) Choice('Mark all as read', Lucide.checkCheck, () => circles.forEach(Circles.instance.markRead)),
      Choice(
        'Rename folder',
        Lucide.pencil,
        () => askCircleWords(context, title: 'Rename folder', initial: folder.name, then: (name) => order.rename(folder.id, name)),
      ),
      Choice('Colour', Lucide.palette, () => _askFolderColour(context, order, folder)),
      Choice('Remove folder', Lucide.folderOpen, () => order.dissolve(folder.id)),
    ],
  );
}

/// The circles' colours to choose the folder's from, or none.
void _askFolderColour(BuildContext context, RailOrder order, RailFolder folder) {
  final t = context.tokens;
  showChoices(
    context,
    title: 'Colour',
    header: Padding(
      padding: EdgeInsets.symmetric(horizontal: t.space(4), vertical: t.space(2)),
      child: Builder(
        builder: (sheet) => CircleHuePicker(
          value: folder.hue,
          onChanged: (hue) {
            order.recolor(folder.id, hue);
            Navigator.of(sheet).maybePop();
          },
        ),
      ),
    ),
    choices: [Choice('No colour', Lucide.x, () => order.recolor(folder.id, ''))],
  );
}
