import 'package:material_ui/material_ui.dart';

/// A color to pick, with a check mark once it is [selected].
class ColorDot extends StatelessWidget {
  final Color color;
  final Color checkColor;
  final double size;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const ColorDot({
    super.key,
    required this.color,
    required this.checkColor,
    required this.size,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: selected ? Theme.of(context).colorScheme.onSurface : Colors.transparent, width: 3),
        ),
        child: selected ? Icon(Icons.check, size: size / 2, color: checkColor) : null,
      ),
    ),
  );
}
