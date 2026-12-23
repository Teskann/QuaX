import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A light that crosses the screen again and again, from its left edge.
class SkeletonLight extends PaintingEffect {
  static const sweepDuration = Duration(milliseconds: 1200);

  final Color color;
  final Color light;
  final double screenWidth;
  final Animation<double> progress;

  const SkeletonLight({required this.color, required this.light, required this.screenWidth, required this.progress})
    // Skeletonizer draws the light again only while its own animation runs
    : super(duration: sweepDuration);

  @override
  Paint createPaint(double t, Rect rect, TextDirection? textDirection) {
    // Not [t], which starts again each time the skeleton is rebuilt
    return Paint()
      ..shader = LinearGradient(
        begin: const Alignment(-1, -0.2),
        end: const Alignment(1, 0.2),
        colors: [color, light, color],
        stops: const [0.2, 0.5, 0.8],
      ).createShader(rect.topLeft + Offset((progress.value * 1.6 - 0.8) * screenWidth, 0) & Size.square(screenWidth));
  }

  @override
  SkeletonLight lerp(PaintingEffect? other, double t) => this;
}
