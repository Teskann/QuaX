import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/ui/system_bar_fade.dart';

Color _backgroundOf(PageRoute<void> route, BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return route.settings.name == routeSettings ? colors.cardsPage : colors.surface;
}

/// Every page but the media shown full screen.
Widget _withSystemBarFade(PageRoute<void> route, BuildContext context, Widget page) =>
    route is MediaViewRoute ? page : SystemBarFade(color: _backgroundOf(route, context), child: page);

/// The default transitions of Android, but for the page that opens: a still picture of it, taken before it has any
/// content, would leave it empty until the end.
class _PageTransitionsBuilder extends PageTransitionsBuilder {
  const _PageTransitionsBuilder();

  static const _android = PredictiveBackPageTransitionsBuilder();

  static final _slide = Tween(
    begin: const Offset(0.25, 0),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeInOutCubicEmphasized));

  // The page that gets covered is gone by then
  static final _visible = CurveTween(curve: const Threshold(0.25));

  static final _unveiled = CurveTween(curve: const Interval(0.25, 0.75));

  @override
  Duration get transitionDuration => _android.transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final page = _withSystemBarFade(route, context, child);
    // The back gesture also runs the animation forward, from the page fully open
    final opens = animation.status == AnimationStatus.forward && !route.popGestureInProgress;
    return _open(
      opens ? animation : kAlwaysCompleteAnimation,
      _android.buildTransitions(route, context, opens ? kAlwaysCompleteAnimation : animation, secondaryAnimation, page),
      background: _backgroundOf(route, context),
    );
  }

  Widget _open(Animation<double> animation, Widget page, {required Color background}) {
    return FadeTransition(
      opacity: _visible.animate(animation),
      child: SlideTransition(
        position: _slide.animate(animation),
        child: _Unveiled(animation: _unveiled.animate(animation), background: background, child: page),
      ),
    );
  }
}

const defaultPageTransitionsTheme = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: _PageTransitionsBuilder(),
  },
);

const noAnimationPageTransitionsTheme = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: _NoAnimationPageTransitionsBuilder(),
  },
);

class _NoAnimationPageTransitionsBuilder extends PageTransitionsBuilder {
  const _NoAnimationPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _withSystemBarFade(route, context, child);
}

/// Fades [child] in under a veil of the color of its [background], which clears. Drawing a whole page through a
/// transparent layer instead is too slow.
class _Unveiled extends StatelessWidget {
  final Animation<double> animation;
  final Color background;
  final Widget child;

  const _Unveiled({required this.animation, required this.background, required this.child});

  @override
  Widget build(BuildContext context) {
    final color = ColorTween(begin: background, end: background.withValues(alpha: 0)).animate(animation);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: color,
              builder: (_, _) => ColoredBox(color: color.value!),
            ),
          ),
        ),
      ],
    );
  }
}
