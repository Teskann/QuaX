import 'package:material_ui/material_ui.dart';

/// A rounded label, in the accent color for an [action].
class Pill extends StatelessWidget {
  final bool action;
  final Widget child;

  const Pill({super.key, this.action = false, required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = action
        ? (colors.primary, colors.onPrimary)
        : (colors.surfaceContainerHigh, colors.onSurface);
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 15),
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: background),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: foreground),
          child: child,
        ),
      ),
    );
  }
}

/// An icon on a gray disc.
class DiscButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const DiscButton({super.key, required this.icon, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    icon: Icon(icon, semanticLabel: label),
    style: discStyle(context),
  );
}

ButtonStyle discStyle(BuildContext context) => IconButton.styleFrom(
  iconSize: 19,
  padding: EdgeInsets.zero,
  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
  foregroundColor: Theme.of(context).colorScheme.onSurface,
  fixedSize: const Size.square(36),
  minimumSize: const Size.square(36),
);
