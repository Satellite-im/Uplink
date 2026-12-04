import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:glacier/glacier.dart';

import '../analytics/analytics.dart';
import '../art/lucide.g.dart';
import '../files/file_platform.dart';
import '../kit/settings_type.dart';
import '../platform_info.dart';
import 'common.dart';

/// A picture over everything, full screen (Matt, 2026-11-19: "when clicking a picture in a chat, like in a circle make
/// it a full screen overlay"): on a dark ground, pinched or scrolled to zoom, a tap or Escape or the cross to go back.
/// [thumb] shows at once while [file] comes ([coming]), so the picture is there the moment it is pressed. [more] is a
/// button at the top for what else can be done with it (Save, Share, its details), done once the overlay has gone. Beside it, Copy and Save (Download
/// on a computer) for the picture itself, wherever it was opened from (GMFB-92, Matt: "clicking should open fullscreen
/// and give us options to copy, download, etc"); [name] is what it is saved as.
Future<void> showPictureOverlay(BuildContext context, {Uint8List? bytes, String? path, Future<String?>? coming, Uint8List? thumb, String? title, String? name, VoidCallback? more}) {
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: true,
    barrierColor: const Color(0xF2000000),
    transitionDuration: const Duration(milliseconds: 180),
    reverseTransitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (context, _, _) => PictureOverlay(bytes: bytes, path: path, coming: coming, thumb: thumb, title: title, name: name, more: more),
    // Grown a little into place over the darkening, as the texts' viewer always did.
    transitionsBuilder: (context, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
    ),
  ));
}

/// The overlay's page ([showPictureOverlay] raises it): the picture from [bytes], or the file at [path] once there.
class PictureOverlay extends StatefulWidget implements UsagePage {
  const PictureOverlay({super.key, this.bytes, this.path, this.coming, this.thumb, this.title, this.name, this.more});
  final Uint8List? bytes;
  final String? path;
  final Future<String?>? coming;
  final Uint8List? thumb;
  final String? title;

  /// What the picture is saved as; else its title where that is a file's name, else "Picture" and the ending its bytes
  /// say.
  final String? name;
  final VoidCallback? more;

  /// What usage events call this page (lib/analytics).
  @override
  String get usagePage => 'picture';

  @override
  State<PictureOverlay> createState() => _PictureOverlayState();
}

class _PictureOverlayState extends State<PictureOverlay> {
  String? _path;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _path = widget.path;
    final coming = widget.coming;
    if (_path == null && coming != null) {
      unawaited(coming.then((p) {
        if (mounted && p != null) setState(() => _path = p);
      }, onError: (Object _) {}));
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  /// The overlay goes and then [PictureOverlay.more] is done, from the page under it: what it opens (a circle's file's
  /// own page) opened behind the picture, once a press (GMFB-110, tintin: "it opens info behind image and you can spam
  /// that button").
  void _more() {
    final more = widget.more;
    if (more == null || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _close();
    more();
  }

  /// The picture as a file, for Copy and Save: its own, or [PictureOverlay.bytes] written to a file of this run's.
  Future<String?> _file() async {
    if (_path != null) return _path;
    final bytes = widget.bytes;
    if (bytes == null) return null;
    final file = File('${Directory.systemTemp.path}${PlatformInfo.pathSeparator}uplink-picture-${bytes.length}-${bytes.hashCode}.${pictureEnding(bytes)}');
    if (!file.existsSync()) await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// What the picture is saved as.
  String get _name {
    final given = widget.name ?? widget.title;
    if (given != null && given.contains('.')) return given;
    final ending = widget.bytes != null ? pictureEnding(widget.bytes!) : (_path?.split('.').last.toLowerCase() ?? 'jpg');
    return 'Picture.$ending';
  }

  Future<void> _copy() async {
    final path = await _file();
    final done = path != null && await FilePlatform.copyPicture(path, _name);
    if (mounted) toast(context, done ? 'Picture copied' : 'Couldn\'t copy the picture', tone: done ? GlacierToastTone.neutral : GlacierToastTone.danger);
  }

  Future<void> _save() async {
    final path = await _file();
    if (path == null) return;
    final said = await FilePlatform.save(path, _name, 'image/${_name.split('.').last.toLowerCase() == 'jpg' ? 'jpeg' : _name.split('.').last.toLowerCase()}');
    if (mounted && said != null) toast(context, said);
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final thumb = widget.thumb;
    final small = thumb == null ? null : Image.memory(thumb, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium);
    Widget? picture;
    if (widget.bytes != null) {
      picture = Image.memory(widget.bytes!, fit: BoxFit.contain, gaplessPlayback: true);
    } else if (_path != null) {
      picture = Image.file(File(_path!), fit: BoxFit.contain, gaplessPlayback: true, errorBuilder: (_, _, _) => small ?? const SizedBox.shrink());
    }
    final shown = picture ?? small;
    // Copy and Save once the picture itself is here, not its small stand-in.
    final have = widget.bytes != null || _path != null;
    return KeyboardListener(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (e) {
        if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) _close();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _close,
        child: Stack(children: [
          Positioned.fill(
            child: InteractiveViewer(
              key: const ValueKey('picture-overlay'),
              maxScale: 6,
              child: Center(
                child: Stack(alignment: Alignment.center, children: [
                  ?shown,
                  if (picture == null) const GhostSpinner(size: 24),
                ]),
              ),
            ),
          ),
          PositionedDirectional(
            top: pad.top + 8,
            start: 8,
            end: 8,
            child: Row(children: [
              Expanded(
                child: Text(
                  widget.title ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: pageText(context.tokens, context.tokens.fontSize('md'), weight: 'semibold', color: const Color(0xE6FFFFFF)),
                ),
              ),
              if (have && FilePlatform.canCopyPicture) IconTap(key: const ValueKey('picture-overlay-copy'), icon: Lucide.copy, label: 'Copy', color: const Color(0xFFFFFFFF), onPressed: () => unawaited(_copy())),
              if (have && FilePlatform.canSave) IconTap(key: const ValueKey('picture-overlay-save'), icon: Lucide.download, label: FilePlatform.canShare && !PlatformInfo.isMacOS ? 'Save' : 'Download', color: const Color(0xFFFFFFFF), onPressed: () => unawaited(_save())),
              if (widget.more != null) IconTap(key: const ValueKey('picture-overlay-more'), icon: Lucide.ellipsis, label: 'More', color: const Color(0xFFFFFFFF), onPressed: _more),
              IconTap(key: const ValueKey('picture-overlay-close'), icon: Lucide.x, label: 'Close', color: const Color(0xFFFFFFFF), onPressed: _close),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The ending a picture's [bytes] say it has: png, gif, webp or heic by their first bytes, else jpg.
String pictureEnding(Uint8List bytes) {
  bool starts(List<int> sig, [int at = 0]) => bytes.length >= at + sig.length && [for (var i = 0; i < sig.length; i++) bytes[at + i] == sig[i]].every((b) => b);
  if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (starts(const [0x47, 0x49, 0x46, 0x38])) return 'gif';
  if (starts(const [0x52, 0x49, 0x46, 0x46]) && starts(const [0x57, 0x45, 0x42, 0x50], 8)) return 'webp';
  if (starts(const [0x66, 0x74, 0x79, 0x70], 4) && (starts(const [0x68, 0x65, 0x69], 8) || starts(const [0x6D, 0x69, 0x66, 0x31], 8))) return 'heic';
  return 'jpg';
}
