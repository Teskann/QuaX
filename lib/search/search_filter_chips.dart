import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/search/search_filter_labels.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/ui/active_filter_chips.dart';

class SearchFilterChips extends StatelessWidget {
  final SearchFilters filters;
  final ValueChanged<ActiveFilter> onRemoved;
  final VoidCallback onTap;

  const SearchFilterChips({super.key, required this.filters, required this.onRemoved, required this.onTap});

  @override
  Widget build(BuildContext context) => ActiveFilterChips(
    labels: {for (final filter in filters.active) filter: activeFilterLabel(L10n.of(context), filter)},
    onRemoved: onRemoved,
    onTap: onTap,
  );
}
