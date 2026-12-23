import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A light that crosses the screen at the same speed in every skeleton.
class SkeletonLight extends PaintingEffect {
  final Color color;
  final Color light;
  final double screenWidth;

  const SkeletonLight({required this.color, required this.light, required this.screenWidth})
    : super(duration: const Duration(milliseconds: 1500));

  @override
  Paint createPaint(double t, Rect rect, TextDirection? textDirection) {
    // [t] starts with each skeleton, the clock is shared
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp.inMilliseconds;
    final progress = now % duration.inMilliseconds / duration.inMilliseconds;
    return Paint()
      ..shader = LinearGradient(
        begin: const Alignment(-1, -0.2),
        end: const Alignment(1, 0.2),
        colors: [color, light, color],
        stops: const [0.2, 0.5, 0.8],
      ).createShader(rect.topLeft + Offset((progress * 2 - 0.9) * screenWidth, 0) & Size.square(screenWidth));
  }

  @override
  SkeletonLight lerp(PaintingEffect? other, double t) => this;
}
