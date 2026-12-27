import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A light that crosses the screen again and again, from its left edge.
class SkeletonLight extends PaintingEffect {
  static const sweepDuration = Duration(milliseconds: 1200);

  final Color color;
  final Color light;
  final double screenWidth;

  const SkeletonLight({required this.color, required this.light, required this.screenWidth})
    : super(duration: sweepDuration);

  @override
  Paint createPaint(double t, Rect rect, TextDirection? textDirection) {
    return Paint()
      ..shader = LinearGradient(
        begin: const Alignment(-1, -0.2),
        end: const Alignment(1, 0.2),
        colors: [color, light, color],
        stops: const [0.2, 0.5, 0.8],
      ).createShader(rect.topLeft + Offset((t * 1.6 - 0.8) * screenWidth, 0) & Size.square(screenWidth));
  }

  @override
  SkeletonLight lerp(PaintingEffect? other, double t) => this;

  // Skeletonizer starts the light again when it changes
  @override
  bool operator ==(Object other) =>
      other is SkeletonLight && color == other.color && light == other.light && screenWidth == other.screenWidth;

  @override
  int get hashCode => Object.hash(color, light, screenWidth);
}
