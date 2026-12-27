import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/ui/skeleton_light.dart';
import 'package:quax/ui/snapshot_boundary.dart';
import 'package:skeletonizer/skeletonizer.dart';

bool animationsEnabled(BuildContext context) =>
    !(PrefService.of(context, listen: false).get<bool>(optionDisableAnimations) ?? false);

/// The gray of what is still to load.
Color skeletonColor(BuildContext context) => Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.11);

/// The light that sweeps across what is still to load.
SkeletonLight skeletonLight(BuildContext context) => SkeletonLight(
  color: skeletonColor(context),
  light: Theme.of(context).colorScheme.skeletonLight,
  screenWidth: MediaQuery.widthOf(context),
);

/// Draws [child] as grey shapes swept by a light, while the real content loads.
class LoadingSkeleton extends StatelessWidget {
  final Widget child;

  const LoadingSkeleton({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: Skeletonizer(
          effect: animationsEnabled(context) ? skeletonLight(context) : SolidColorEffect(color: skeletonColor(context)),
          textBoneBorderRadius: TextBoneBorderRadius(BorderRadius.circular(6)),
          child: child,
        ),
      ),
    );
  }
}

/// Shows [child] while the skeleton it replaces fades out over it. The skeleton is a picture by then: fading the
/// widgets themselves is too slow.
class FadeFromSkeleton extends StatefulWidget {
  /// Whether [child] shows its skeleton
  final bool loading;

  final Widget child;

  const FadeFromSkeleton({super.key, required this.loading, required this.child});

  @override
  State<FadeFromSkeleton> createState() => _FadeFromSkeletonState();
}

class _FadeFromSkeletonState extends State<FadeFromSkeleton> with SingleTickerProviderStateMixin {
  final _childKey = GlobalKey();
  late final _skeletonOpacity = AnimationController(vsync: this, duration: const Duration(milliseconds: 250));
  ui.Image? _skeleton;

  @override
  void initState() {
    super.initState();
    _skeletonOpacity.addStatusListener((status) {
      if (status.isDismissed) _forgetSkeleton();
    });
  }

  @override
  void didUpdateWidget(FadeFromSkeleton old) {
    super.didUpdateWidget(old);
    if (old.loading && !widget.loading) _fadeOut();
  }

  @override
  void dispose() {
    _skeletonOpacity.dispose();
    _forgetSkeleton();
    super.dispose();
  }

  void _fadeOut() {
    if (!animationsEnabled(context)) return;
    _forgetSkeleton();
    _skeleton = (_childKey.currentContext?.findRenderObject() as RenderSnapshotBoundary?)?.picture();
    if (_skeleton != null) _skeletonOpacity.reverse(from: 1);
  }

  void _forgetSkeleton() {
    _skeleton?.dispose();
    _skeleton = null;
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      SnapshotBoundary(key: _childKey, child: widget.child),
      Positioned.fill(
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: _skeletonOpacity,
            builder: (context, _) => RawImage(
              image: _skeleton,
              scale: MediaQuery.devicePixelRatioOf(context),
              fit: BoxFit.none,
              alignment: Alignment.topLeft,
              opacity: _skeletonOpacity,
            ),
          ),
        ),
      ),
    ],
  );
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
