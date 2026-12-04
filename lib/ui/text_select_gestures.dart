import 'package:flutter/widgets.dart';

/// Choosing words with the mouse in a bare [EditableText] (GMFB-99, tintin, Windows 0.13.7: "if you are typing the
/// message you can't select it (only with ctrl and arrows)"): a drag across them, a double click for a word, a triple
/// for the line, a shift click to stretch the choice, as [TextField] gives its own and Glacier's fields theirs
/// (packages/glacier/lib/src/components/field_core.dart). The field is named by [editableKey] and set
/// `rendererIgnoresPointer: true`, so these gestures, not its own, take the pointer. A touch keeps its long press and
/// handles, as the builder gives every platform.
class TextSelectGestures extends StatefulWidget {
  const TextSelectGestures({super.key, required this.editableKey, required this.child, this.enabled = true});
  final GlobalKey<EditableTextState> editableKey;
  final Widget child;
  final bool enabled;

  @override
  State<TextSelectGestures> createState() => _TextSelectGesturesState();
}

class _TextSelectGesturesState extends State<TextSelectGestures> implements TextSelectionGestureDetectorBuilderDelegate {
  late final _gestures = TextSelectionGestureDetectorBuilder(delegate: this);

  @override
  GlobalKey<EditableTextState> get editableTextKey => widget.editableKey;

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => widget.enabled;

  @override
  Widget build(BuildContext context) => _gestures.buildGestureDetector(behavior: HitTestBehavior.translucent, child: widget.child);
}
