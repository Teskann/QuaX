import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/action_row.dart';

/// Settings that go together, each on its own card. The first and the last ones round the corners of the group.
class SettingsBlock extends StatelessWidget {
  static const _outerCorner = Radius.circular(18);
  static const _innerCorner = Radius.circular(4);

  final List<Widget> children;

  const SettingsBlock({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    child: Column(
      spacing: 2,
      children: [
        for (final (index, child) in children.indexed)
          _card(context, child, isFirst: index == 0, isLast: index == children.length - 1),
      ],
    ),
  );

  Widget _card(BuildContext context, Widget child, {required bool isFirst, required bool isLast}) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: theme.brightness == Brightness.light ? theme.colorScheme.surface : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: isFirst ? _outerCorner : _innerCorner,
          bottom: isLast ? _outerCorner : _innerCorner,
        ),
      ),
      child: child,
    );
  }
}

/// Opens a page or starts an action.
class SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback onTap;

  const SettingsRow({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      minTileHeight: 66,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      horizontalTitleGap: 16,
      leading: Icon(icon, color: colors.onSurface),
      title: Text(title, style: rowTitleStyle),
      subtitle: detail == null ? null : Text(detail!, style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant)),
      onTap: onTap,
    );
  }
}
