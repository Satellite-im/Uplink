import 'package:flutter/widgets.dart';

import 'blueprint.dart';

/// A page that says one thing in place of Uplink Admin in a browser: that it is open in another tab, or can't run here.
/// Uplink's own (lib/web/app.dart WebNotice) in the admin's look, with its colours written out, since it stands before
/// any stylesheet is loaded.
class AdminNotice extends StatefulWidget {
  const AdminNotice({super.key, required this.words, this.more, this.action, this.onAction});
  final String words;
  final String? more;

  /// A button under the words, and what it does; while that runs the button says so and can't be pressed again.
  final String? action;
  final Future<void> Function()? onAction;

  @override
  State<AdminNotice> createState() => _AdminNoticeState();
}

class _AdminNoticeState extends State<AdminNotice> {
  static const _surface = Color(0xFF0D1012), _line = Color(0x57B5BFC9), _busyFill = Color(0xFF202529);
  static const _ink = Color(0xFFEBEFF2), _soft = Color(0xFFB4BBC3), _accent = Color(0xFF8DBFDF), _onAccent = Color(0xFF0A0E11);
  static const _face = TextStyle(fontFamily: 'Inter Variable', decoration: TextDecoration.none, color: _ink);

  bool _busy = false;

  /// Runs the button's action, once at a time.
  Future<void> _go() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onAction!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: BlueprintGround(
          fixed: true,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: BlueprintCorners(
                  fixed: true,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: _surface, border: Border.all(color: _line)),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Image(image: AssetImage('assets/art/ghost-mark.png'), width: 40, height: 40, excludeFromSemantics: true),
                              const SizedBox(width: 12),
                              Text('ADMIN', style: _face.copyWith(fontSize: 12, letterSpacing: 1.4, fontWeight: FontWeight.w600, color: _accent)),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Text(widget.words, style: _face.copyWith(fontSize: 18, height: 1.35, fontWeight: FontWeight.w600)),
                          if (widget.more != null) ...[
                            const SizedBox(height: 8),
                            Text(widget.more!, style: _face.copyWith(fontSize: 14, height: 1.5, color: _soft)),
                          ],
                          if (widget.action != null) ...[
                            const SizedBox(height: 24),
                            Semantics(
                              button: true,
                              enabled: !_busy,
                              label: widget.action,
                              excludeSemantics: true,
                              child: GestureDetector(
                                key: const ValueKey('admin-notice-action'),
                                behavior: HitTestBehavior.opaque,
                                onTap: _busy ? null : _go,
                                child: MouseRegion(
                                  cursor: _busy ? SystemMouseCursors.basic : SystemMouseCursors.click,
                                  child: Container(
                                    width: double.infinity,
                                    alignment: Alignment.center,
                                    color: _busy ? _busyFill : _accent,
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                    child: Text(
                                      _busy ? 'Opening…' : widget.action!,
                                      style: _face.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: _busy ? _soft : _onAccent),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
