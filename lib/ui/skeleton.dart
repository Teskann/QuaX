import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/ui/skeleton_light.dart';
import 'package:skeletonizer/skeletonizer.dart';

bool animationsEnabled(BuildContext context) =>
    !(PrefService.of(context, listen: false).get<bool>(optionDisableAnimations) ?? false);

/// Draws [child] as grey shapes swept by a light, while the real content loads.
class LoadingSkeleton extends StatefulWidget {
  final Widget child;

  const LoadingSkeleton({super.key, required this.child});

  @override
  State<LoadingSkeleton> createState() => _LoadingSkeletonState();
}

class _LoadingSkeletonState extends State<LoadingSkeleton> with SingleTickerProviderStateMixin {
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
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Skeletonizer(
          effect: _effect(context),
          textBoneBorderRadius: TextBoneBorderRadius(BorderRadius.circular(6)),
          child: widget.child,
        ),
      ),
    );
  }

  PaintingEffect _effect(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurface;
    final base = color.withValues(alpha: 0.11);
    if (!_animated) return SolidColorEffect(color: base);
    return SkeletonLight(
      color: base,
      light: color.withValues(alpha: theme.brightness == Brightness.dark ? 0.26 : 0.03),
      screenWidth: MediaQuery.widthOf(context),
      progress: _sweep,
    );
  }
}

/// Shows [child], just loaded, while [skeleton] fades out if there was one.
class FadeFromSkeleton extends StatelessWidget {
  final Widget? skeleton;
  final Widget child;

  const FadeFromSkeleton({super.key, required this.skeleton, required this.child});

  @override
  Widget build(BuildContext context) {
    final fades = skeleton != null && animationsEnabled(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: fades ? const Duration(milliseconds: 250) : Duration.zero,
      builder: (_, shown, child) => Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: shown, child: child),
          if (shown < 1) IgnorePointer(child: Opacity(opacity: 1 - shown, child: skeleton)),
        ],
      ),
      child: child,
    );
  }
}

/// The skeleton of a whole page: [header], then [count] times [item].
class SkeletonPage extends StatelessWidget {
  final Widget? header;
  final Widget item;
  final int count;

  const SkeletonPage(this.item, {super.key, this.header, this.count = 16});

  @override
  Widget build(BuildContext context) => LoadingSkeleton(
    child: ConstrainedBox(
      // Still shows when the content above it fills the screen
      constraints: const BoxConstraints(minHeight: 200),
      child: ClipRect(
        child: CustomSingleChildLayout(
          delegate: const _UnboundedHeight(),
          child: Column(mainAxisSize: MainAxisSize.min, children: [?header, ...List.filled(count, item)]),
        ),
      ),
    ),
  );
}

class _UnboundedHeight extends SingleChildLayoutDelegate {
  const _UnboundedHeight();

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth);

  @override
  bool shouldRelayout(_UnboundedHeight old) => false;
}
