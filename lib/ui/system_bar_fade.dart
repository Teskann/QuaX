import 'package:material_ui/material_ui.dart';

/// Hides, from top to bottom, what is behind it.
LinearGradient fadeInto(Color color, {required List<double> stops}) => LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [color.withValues(alpha: 0), color],
  stops: stops,
);

/// Fades what scrolls behind the navigation bar of Android into the [color] of the page, so that its buttons stay
/// readable.
class SystemBarFade extends StatelessWidget {
  final Color color;
  final Widget child;

  const SystemBarFade({super.key, required this.color, required this.child});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: MediaQuery.paddingOf(context).bottom,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: fadeInto(color, stops: const [0, 0.6])),
          ),
        ),
      ),
    ],
  );
}

/// Hides what scrolls behind the status bar of Android once the bar of the page is away, so that the clock and the icons
/// stay readable.
class StatusBarCover extends StatelessWidget {
  final Widget child;

  const StatusBarCover({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        height: MediaQuery.paddingOf(context).top,
        child: ColoredBox(color: Theme.of(context).colorScheme.surface),
      ),
    ],
  );
}
