import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/utils/content_filter.dart';

/// The page that edits the filters of a search, one [FilterSection] after the other.
class FiltersPage extends StatelessWidget {
  final VoidCallback onClearAll;
  final VoidCallback onShowResults;
  final Widget child;

  const FiltersPage({super.key, required this.onClearAll, required this.onShowResults, required this.child});

  static Future<T?> open<T>(BuildContext context, WidgetBuilder builder) {
    // Otherwise the search bar takes the focus back when the page closes, and the keyboard covers the results
    FocusManager.instance.primaryFocus?.unfocus();
    return Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: builder));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.close, semanticLabel: l10n.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(l10n.filters),
        actions: [TextButton(onPressed: onClearAll, child: Text(l10n.search_filters_clear_all))],
      ),
      // In the body rather than the bottom bar, so the button rises with the keyboard
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: child),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: onShowResults,
                child: Text(l10n.search_filters_show_results),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FilterSection extends StatelessWidget {
  final String title;
  final String summary;
  final bool initiallyExpanded;
  final List<Widget> children;

  const FilterSection({
    super.key,
    required this.title,
    required this.summary,
    required this.children,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
        subtitle: Text(
          summary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
        ),
        initiallyExpanded: initiallyExpanded,
        shape: const Border(),
        textColor: colors.onSurface,
        iconColor: colors.onSurfaceVariant,
        childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: children)],
      ),
    );
  }
}

/// Picks one of the values of a filter.
class FilterChoices<T> extends StatelessWidget {
  final Map<T, String> labels;
  final T chosen;
  final ValueChanged<T> onChosen;

  const FilterChoices({super.key, required this.labels, required this.chosen, required this.onChosen});

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    showSelectedIcon: false,
    segments: [
      for (final MapEntry(key: value, value: label) in labels.entries)
        ButtonSegment(value: value, label: Text(label)),
    ],
    selected: {chosen},
    onSelectionChanged: (selected) => onChosen(selected.first),
  );
}

class LabeledFilter extends StatelessWidget {
  final String label;
  final Widget child;

  const LabeledFilter({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [Text(label, style: Theme.of(context).textTheme.labelLarge), child],
  );
}

/// Includes, excludes or only keeps one kind of post.
class ContentFilterField extends StatelessWidget {
  final String label;
  final ContentFilter value;
  final ValueChanged<ContentFilter> onChanged;

  const ContentFilterField({super.key, required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return LabeledFilter(
      label: label,
      child: FilterChoices(
        labels: {
          ContentFilter.include: l10n.search_filters_include,
          ContentFilter.only: l10n.search_filters_only,
          ContentFilter.exclude: l10n.search_filters_exclude,
        },
        chosen: value,
        onChosen: onChanged,
      ),
    );
  }
}
