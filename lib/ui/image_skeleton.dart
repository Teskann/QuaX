import 'package:extended_image/extended_image.dart';
import 'package:flutter/widgets.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/ui/skeleton_light.dart';

/// Shows a skeleton instead of a spinner in every image that loads, except in a photo opened full screen.
void useSkeletonsForImages() {
  final fallback = ExtendedImage.globalStateWidgetBuilder;
  ExtendedImage.globalStateWidgetBuilder = (context, state) =>
      state.extendedImageLoadState == LoadState.loading && !state.imageWidget.enableSlideOutPage
      ? const ImageSkeleton()
      : fallback(context, state);
}

/// An image that loads: a gray block swept by a light. A feed shows many at once, so each frame only paints the light
/// again, where [LoadingSkeleton] would build its shapes again.
class ImageSkeleton extends StatefulWidget {
  const ImageSkeleton({super.key});

  @override
  State<ImageSkeleton> createState() => _ImageSkeletonState();
}

class _ImageSkeletonState extends State<ImageSkeleton> with SingleTickerProviderStateMixin {
  late final _animated = animationsEnabled(context);
  late final _sweep = AnimationController(vsync: this, duration: SkeletonLight.sweepDuration);

  @override
  void initState() {
    super.initState();
    if (_animated) _sweep.repeat();
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LimitedBox(
    // Some images only know their height once loaded
    maxHeight: 200,
    child: _animated
        ? RepaintBoundary(
            child: CustomPaint(painter: _LightPainter(skeletonLight(context), _sweep), child: const SizedBox.expand()),
          )
        : ColoredBox(color: skeletonColor(context), child: const SizedBox.expand()),
  );
}

class _LightPainter extends CustomPainter {
  final SkeletonLight light;
  final Animation<double> sweep;

  _LightPainter(this.light, this.sweep) : super(repaint: sweep);

  @override
  void paint(Canvas canvas, Size size) {
    final block = Offset.zero & size;
    canvas.drawRect(block, light.createPaint(sweep.value, block, null));
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.light != light;
}
