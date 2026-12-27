import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/skeleton.dart' show animationsEnabled;

Duration _switchDuration(BuildContext context) =>
    animationsEnabled(context) ? const Duration(milliseconds: 300) : Duration.zero;

/// Crossfades the symbol of a play button with what takes its place, such as its loading.
class PlaySymbolSwitcher extends StatelessWidget {
  final Widget child;

  const PlaySymbolSwitcher({super.key, required this.child});

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: _switchDuration(context),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(animation), child: child),
    ),
    child: child,
  );
}

/// The play symbol, which spins into the pause one while the video plays.
class PlayPauseGlyph extends StatelessWidget {
  final bool playing;
  final double size;

  const PlayPauseGlyph({super.key, required this.playing, required this.size});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(end: playing ? 1 : 0),
    duration: _switchDuration(context),
    curve: Curves.easeInOut,
    builder: (_, progress, _) => CustomPaint(size: Size.square(size), painter: _PlayPausePainter(progress)),
  );
}

class _PlayPausePainter extends CustomPainter {
  /// 0 for play, 1 for pause.
  final double progress;

  const _PlayPausePainter(this.progress);

  /// The two halves of the triangle and the two bars, corner by corner, in a square of 64. The bars lie flat: a quarter
  /// turn stands them up.
  static const _play = [
    [Offset(23, 19), Offset(47, 32), Offset(47, 32), Offset(23, 32)],
    [Offset(23, 32), Offset(47, 32), Offset(47, 32), Offset(23, 45)],
  ];
  static const _pause = [
    [Offset(18, 21.5), Offset(46, 21.5), Offset(46, 23.5), Offset(18, 23.5)],
    [Offset(18, 40.5), Offset(46, 40.5), Offset(46, 42.5), Offset(18, 42.5)],
  ];

  Path _half(int index) => Path()
    ..addPolygon([
      for (final (corner, from) in _play[index].indexed) Offset.lerp(from, _pause[index][corner], progress)!,
    ], true);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 64)
      ..translate(32, 32)
      ..rotate(progress * pi / 2)
      ..translate(-32, -32);
    final symbol = _half(0)..addPath(_half(1), Offset.zero);
    final paint = Paint()..color = Colors.black;
    canvas.drawPath(symbol, paint);
    // Rounds the corners
    canvas.drawPath(
      symbol,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_PlayPausePainter old) => old.progress != progress;
}
