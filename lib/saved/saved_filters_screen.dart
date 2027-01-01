import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/saved/saved_filters.dart';
import 'package:quax/saved/saved_order.dart';
import 'package:quax/saved/stored_post.dart';
import 'package:quax/utils/content_filter.dart';
import 'package:quax/ui/filters_page.dart';

String _mediaLabel(L10n l10n, PostMedia media) => switch (media) {
  PostMedia.images => l10n.search_filters_images,
  PostMedia.videos => l10n.videos,
  PostMedia.gifs => l10n.gifs,
};

String _sortLabel(L10n l10n, SavedSort sort) => switch (sort) {
  SavedSort.dateSaved => l10n.date_saved,
  SavedSort.datePosted => l10n.date_posted,
};

String _directionLabel(L10n l10n, {required bool oldestFirst}) => oldestFirst ? l10n.oldest_first : l10n.newest_first;

String savedFilterLabel(L10n l10n, SavedFilter filter) => switch (filter) {
  SavedArticlesFilter(articles: ContentFilter.only) => l10n.search_filters_chip_articles_only,
  SavedArticlesFilter() => l10n.search_filters_chip_no_articles,
  SavedMediaFilter(:final media) => _mediaLabel(l10n, media),
};

typedef SavedFiltersDraft = ({SavedFilters filters, SavedOrder order});

class SavedFiltersDraftModel extends Store<SavedFiltersDraft> {
  SavedFiltersDraftModel(super.initial);

  void set({SavedFilters? filters, SavedOrder? order}) =>
      update((filters: filters ?? state.filters, order: order ?? state.order));
}

/// Edits the filters and the order of the saved posts, and gives them back when the results are asked for.
class SavedFiltersScreen extends StatefulWidget {
  final SavedFiltersDraft initial;

  const SavedFiltersScreen({super.key, required this.initial});

  static Future<SavedFiltersDraft?> open(BuildContext context, SavedFiltersDraft initial) =>
      FiltersPage.open(context, (_) => SavedFiltersScreen(initial: initial));

  @override
  State<SavedFiltersScreen> createState() => _SavedFiltersScreenState();
}

class _SavedFiltersScreenState extends State<SavedFiltersScreen> {
  late final _draft = SavedFiltersDraftModel(widget.initial);

  @override
  void dispose() {
    _draft.destroy();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return FiltersPage(
      onClearAll: () => _draft.set(filters: SavedFilters.none, order: const SavedOrder()),
      onShowResults: () => Navigator.pop(context, _draft.state),
      child: ScopedBuilder<SavedFiltersDraftModel, SavedFiltersDraft>(
        store: _draft,
        onState: (_, draft) =>
            ListView(children: [_sortSection(l10n, draft.order), _contentSection(l10n, draft.filters)]),
      ),
    );
  }

  Widget _sortSection(L10n l10n, SavedOrder order) => FilterSection(
    title: l10n.sort_by,
    summary: '${_sortLabel(l10n, order.sort)}, ${_directionLabel(l10n, oldestFirst: order.oldestFirst)}',
    initiallyExpanded: true,
    children: [
      FilterChoices(
        labels: {for (final sort in SavedSort.values) sort: _sortLabel(l10n, sort)},
        chosen: order.sort,
        onChosen: (sort) => _draft.set(order: order.copyWith(sort: sort)),
      ),
      FilterChoices(
        labels: {for (final value in [false, true]) value: _directionLabel(l10n, oldestFirst: value)},
        chosen: order.oldestFirst,
        onChosen: (oldestFirst) => _draft.set(order: order.copyWith(oldestFirst: oldestFirst)),
      ),
    ],
  );

  Widget _contentSection(L10n l10n, SavedFilters filters) {
    final active = filters.active.map((filter) => savedFilterLabel(l10n, filter));
    return FilterSection(
      title: l10n.search_filters_content,
      summary: active.isEmpty ? l10n.search_filters_no_filter : active.join(', '),
      initiallyExpanded: true,
      children: [
        ContentFilterField(
          label: l10n.articles,
          value: filters.articles,
          onChanged: (articles) => _draft.set(filters: filters.withArticles(articles)),
        ),
        LabeledFilter(
          label: l10n.media,
          child: FilterChoices(
            labels: {null: l10n.all, for (final media in PostMedia.values) media: _mediaLabel(l10n, media)},
            chosen: filters.media,
            onChosen: (media) => _draft.set(filters: filters.withMedia(media)),
          ),
        ),
      ],
    );
  }
}
