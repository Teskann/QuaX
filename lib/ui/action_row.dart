import 'package:material_ui/material_ui.dart';

const rowTitleStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w500);

/// A line without a card, for an account or another option to pick.
class ActionRow extends StatelessWidget {
  static const leadingSize = 48.0;

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  const ActionRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    required this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    horizontalTitleGap: 14,
    minTileHeight: 66,
    leading: leading,
    title: Text(title, style: rowTitleStyle),
    subtitle: subtitle == null
        ? null
        : Text(subtitle!, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    trailing: trailing,
    onTap: onTap,
  );
}

class IconActionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const IconActionRow({super.key, required this.icon, required this.title, this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ActionRow(
      leading: CircleAvatar(
        radius: ActionRow.leadingSize / 2,
        backgroundColor: colors.surfaceContainerHigh,
        child: Icon(icon, color: colors.onSurface),
      ),
      title: title,
      subtitle: subtitle,
      trailing: Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      onTap: onTap,
    );
  }
}
