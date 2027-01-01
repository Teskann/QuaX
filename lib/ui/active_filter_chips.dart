import 'package:material_ui/material_ui.dart';

/// The active filters of a search, each removable from its chip.
class ActiveFilterChips<T> extends StatelessWidget {
  final Map<T, String> labels;
  final ValueChanged<T> onRemoved;
  final VoidCallback onTap;

  const ActiveFilterChips({super.key, required this.labels, required this.onRemoved, required this.onTap});

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        spacing: 8,
        children: [
          for (final MapEntry(key: filter, value: label) in labels.entries)
            InputChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              labelStyle: Theme.of(context).textTheme.labelMedium,
              label: Text(label),
              onPressed: onTap,
              onDeleted: () => onRemoved(filter),
            ),
        ],
      ),
    ),
  );
}
