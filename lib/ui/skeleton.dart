import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/ui/skeleton_light.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// Draws [child] as grey shapes swept by a light, while the real content loads.
class LoadingSkeleton extends StatelessWidget {
  static const _fadeDuration = Duration(milliseconds: 400);
  // Hidden at first, so that a quick load does not flash
  static const _hiddenShare = 0.4;

  final Widget child;

  const LoadingSkeleton({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final animated = !(PrefService.of(context, listen: false).get<bool>(optionDisableAnimations) ?? false);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: _fadeDuration,
      curve: animated ? const Interval(_hiddenShare, 1) : const Threshold(_hiddenShare),
      builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: Skeletonizer(
            effect: _effect(context, animated: animated),
            textBoneBorderRadius: TextBoneBorderRadius(BorderRadius.circular(6)),
            child: child,
          ),
        ),
      ),
    );
  }

  PaintingEffect _effect(BuildContext context, {required bool animated}) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurface;
    final base = color.withValues(alpha: 0.11);
    if (!animated) return SolidColorEffect(color: base);
    return SkeletonLight(
      color: base,
      light: color.withValues(alpha: theme.brightness == Brightness.dark ? 0.26 : 0.03),
      screenWidth: MediaQuery.widthOf(context),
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
