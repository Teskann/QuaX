import 'package:material_ui/material_ui.dart';

/// A button under a post. Lighter than the buttons of Material, which made the feed slow: each post has seven.
class FooterButton extends StatelessWidget {
  final Widget icon;
  final String? label;
  final Color? color;
  final VoidCallback? onPressed;
  final EdgeInsetsGeometry padding;

  const FooterButton({
    super.key,
    required this.icon,
    this.label,
    this.color,
    this.onPressed,
    this.padding = const EdgeInsetsDirectional.only(end: 10, top: 11, bottom: 11),
  });

  @override
  Widget build(BuildContext context) {
    final label = this.label;
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Padding(
          padding: padding,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              if (label != null && label.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(label, style: TextStyle(color: color, fontSize: 13)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
