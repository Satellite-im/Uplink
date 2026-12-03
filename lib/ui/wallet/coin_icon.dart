/// The coins' and networks' own faces, for the wallet's pages, panel and cards (Matt, 2026-11-28: "Add icons for all the
/// currencies"). Each is a disc in the coin's colour with its mark on it, drawn here (no picture is fetched):
///
/// - **ETH**: Ethereum's diamond, on its blue-violet.
/// - **MON**: Monad's hollow diamond, on its purple.
/// - **USDC**: a dollar sign between two arcs, on USDC's blue, with a small badge of its network at its foot, so USDC
///   on Ethereum and USDC on Monad are told apart at a glance as well as by name ("so we dont get confused").
///
/// The colours are the coins' own, the same in every look and theme: they are what the coin looks like in a wallet.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../wallet/chains.dart';

/// A coin's or a network's colour.
abstract final class CoinColors {
  static const ethereum = Color(0xFF627EEA);
  static const monad = Color(0xFF836EF9);
  static const usdc = Color(0xFF2775CA);
  static const base = Color(0xFF0052FF);
  static const solana = Color(0xFF14151A);

  static Color ofChain(WalletChain chain) => chain == WalletChain.monad ? monad : (chain == WalletChain.base ? base : (chain == WalletChain.solana ? solana : ethereum));
  static Color of(WalletAsset asset) => asset.native ? ofChain(asset.chain) : usdc;
}

/// [asset]'s face, [size] across. [badge]: USDC wears its network's at its foot (on by default).
class CoinIcon extends StatelessWidget {
  const CoinIcon(this.asset, {super.key, this.size = 28, this.badge = true});
  final WalletAsset asset;
  final double size;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final coin = SizedBox.square(dimension: size, child: CustomPaint(painter: _CoinPainter(asset.native ? _markOf(asset.chain) : _Mark.usdc, CoinColors.of(asset))));
    if (asset.native || !badge) return Semantics(label: asset.label, child: coin);
    final small = size * 0.46;
    return Semantics(
      label: asset.label,
      child: SizedBox.square(
        dimension: size,
        child: Stack(clipBehavior: Clip.none, children: [
          coin,
          PositionedDirectional(
            end: -size * 0.08,
            bottom: -size * 0.08,
            child: Container(
              padding: EdgeInsets.all(size * 0.045),
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFFFFFF)),
              child: NetworkIcon(asset.chain, size: small),
            ),
          ),
        ]),
      ),
    );
  }
}

/// [chain]'s own face: its coin's mark on its colour.
class NetworkIcon extends StatelessWidget {
  const NetworkIcon(this.chain, {super.key, this.size = 20});
  final WalletChain chain;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: chain.name,
        child: SizedBox.square(dimension: size, child: CustomPaint(painter: _CoinPainter(chain == WalletChain.base ? _Mark.base : _markOf(chain), CoinColors.ofChain(chain)))),
      );
}

enum _Mark { ethereum, monad, usdc, base, solana }

/// A chain's own coin's mark: Ether wears Ethereum's on Base too, on Base's blue.
_Mark _markOf(WalletChain chain) => chain == WalletChain.monad ? _Mark.monad : (chain == WalletChain.solana ? _Mark.solana : _Mark.ethereum);

class _CoinPainter extends CustomPainter {
  const _CoinPainter(this.mark, this.color);
  final _Mark mark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    canvas.drawCircle(Offset(size.width / 2, size.height / 2), size.width / 2, Paint()..color = color);
    final white = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..isAntiAlias = true;
    Offset p(double x, double y) => Offset(x * s, y * s);
    switch (mark) {
      case _Mark.ethereum:
        // The diamond: its top half and its foot, each a light face and a shaded one.
        final light = Path()..addPolygon([p(12, 4), p(12, 15.2), p(7, 12.3)], true);
        final shade = Path()..addPolygon([p(12, 4), p(17, 12.3), p(12, 15.2)], true);
        final footLight = Path()..addPolygon([p(7, 13.4), p(12, 16.4), p(12, 20)], true);
        final footShade = Path()..addPolygon([p(17, 13.4), p(12, 20), p(12, 16.4)], true);
        canvas.drawPath(light, white);
        canvas.drawPath(footLight, white);
        final dim = Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.72);
        canvas.drawPath(shade, dim);
        canvas.drawPath(footShade, dim);
      case _Mark.base:
        // Base's own: a white disc with a bar cut in from its left, at its middle.
        final disc = Path()..addOval(Rect.fromCircle(center: p(12, 12), radius: 7.6 * s));
        final bar = Path()..addRect(Rect.fromLTRB(3.6 * s, 10.9 * s, 14.2 * s, 13.1 * s));
        canvas.drawPath(Path.combine(PathOperation.difference, disc, bar), white);
      case _Mark.solana:
        // Solana's: three slanted bars on near-black, the middle one leaning the other way, in its green to purple.
        final bars = [
          (top: 7.0, ahead: true, c: const Color(0xFF14F195)),
          (top: 10.9, ahead: false, c: const Color(0xFF80ECFF)),
          (top: 14.8, ahead: true, c: const Color(0xFF9945FF)),
        ];
        for (final b in bars) {
          final y0 = b.top * s, y1 = (b.top + 2.3) * s, l = 6.6 * s, r = 17.4 * s, lean = 1.8 * s;
          final bar = Path()
            ..addPolygon(b.ahead ? [Offset(l + lean, y0), Offset(r, y0), Offset(r - lean, y1), Offset(l, y1)] : [Offset(l, y0), Offset(r - lean, y0), Offset(r, y1), Offset(l + lean, y1)], true);
          canvas.drawPath(bar, Paint()..color = b.c);
        }
      case _Mark.monad:
        // A rounded square stood on its corner, hollow.
        canvas.save();
        canvas.translate(12 * s, 12 * s);
        canvas.rotate(math.pi / 4);
        final outer = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 10.6 * s, height: 10.6 * s), Radius.circular(3.4 * s));
        final inner = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 4.8 * s, height: 4.8 * s), Radius.circular(1.6 * s));
        canvas.drawDRRect(outer, inner, white);
        canvas.restore();
      case _Mark.usdc:
        // A dollar sign between two arcs.
        final ring = Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * s
          ..strokeCap = StrokeCap.round;
        final r = Rect.fromCircle(center: p(12, 12), radius: 7.4 * s);
        canvas.drawArc(r, math.pi * 0.62, math.pi * 0.76, false, ring);
        canvas.drawArc(r, -math.pi * 0.38, math.pi * 0.76, false, ring);
        final stroke = Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.55 * s
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        // The S: from the top right, round the top left, across, round the bottom right, to the bottom left.
        final dollar = Path()
          ..moveTo(14.6 * s, 9.4 * s)
          ..cubicTo(14.2 * s, 8.4 * s, 13.2 * s, 7.9 * s, 12 * s, 7.9 * s)
          ..cubicTo(10.4 * s, 7.9 * s, 9.4 * s, 8.8 * s, 9.4 * s, 9.9 * s)
          ..cubicTo(9.4 * s, 12.6 * s, 14.6 * s, 11.3 * s, 14.6 * s, 14.1 * s)
          ..cubicTo(14.6 * s, 15.3 * s, 13.5 * s, 16.1 * s, 12 * s, 16.1 * s)
          ..cubicTo(10.7 * s, 16.1 * s, 9.7 * s, 15.5 * s, 9.3 * s, 14.5 * s);
        canvas.drawPath(dollar, stroke);
        canvas.drawLine(p(12, 6.3), p(12, 7.9), stroke);
        canvas.drawLine(p(12, 16.1), p(12, 17.7), stroke);
    }
  }

  @override
  bool shouldRepaint(_CoinPainter old) => old.mark != mark || old.color != color;
}
