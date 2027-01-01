import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/search/search_filter_fields.dart';
import 'package:quax/search/search_filter_labels.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/search/search_model.dart';
import 'package:quax/ui/filters_page.dart';

/// Edits the filters of a search, and gives them back when the results are asked for.
class SearchFiltersScreen extends StatefulWidget {
  final SearchFilters initial;

  const SearchFiltersScreen({super.key, required this.initial});

  static Future<SearchFilters?> open(BuildContext context, SearchFilters initial) =>
      FiltersPage.open(context, (_) => SearchFiltersScreen(initial: initial));

  @override
  State<SearchFiltersScreen> createState() => _SearchFiltersScreenState();
}

class _SearchFiltersScreenState extends State<SearchFiltersScreen> {
  late final SearchFiltersModel _draft = SearchFiltersModel(widget.initial);

  @override
  void dispose() {
    _draft.destroy();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FiltersPage(
      onClearAll: () => _draft.set(SearchFilters.none),
      onShowResults: () => Navigator.pop(context, _draft.state),
      child: Theme(
        data: theme.copyWith(
          inputDecorationTheme: filterFieldTheme(context),
          textTheme: theme.textTheme.copyWith(bodyLarge: theme.textTheme.bodyLarge!.copyWith(fontSize: 15)),
        ),
        child: ScopedBuilder<SearchFiltersModel, SearchFilters>(
          store: _draft,
          onState: (_, filters) => _FilterSections(filters: filters, onChanged: _draft.set),
        ),
      ),
    );
  }
}

class _FilterSections extends StatelessWidget {
  final SearchFilters filters;
  final ValueChanged<SearchFilters> onChanged;

  const _FilterSections({required this.filters, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final active = filters.active;
    String summary(bool Function(ActiveFilter) inSection) {
      final labels = active.where(inSection).map((filter) => activeFilterLabel(l10n, filter));
      return labels.isEmpty ? l10n.search_filters_no_filter : labels.join(', ');
    }

    return ListView(
      children: [
        FilterSection(
          title: l10n.language,
          summary: _languageSummary(context),
          initiallyExpanded: true,
          children: [_LanguageFilter(filters: filters, onChanged: onChanged)],
        ),
        FilterSection(
          title: l10n.search_filters_words,
          summary: summary((f) => f is AnyWordsFilter || f is NoneWordFilter || f is HashtagFilter),
          children: _wordFields(l10n),
        ),
        FilterSection(
          title: l10n.search_filters_accounts,
          summary: summary((f) => f is FromFilter || f is ToFilter || f is MentionFilter),
          children: _accountFields(l10n),
        ),
        FilterSection(
          title: l10n.search_filters_content,
          summary: summary((f) => f is RepliesFilter || f is LinksFilter || f is MediaTypeFilter || f is RepostsFilter),
          children: [_ContentFilters(filters: filters, onChanged: onChanged)],
        ),
        FilterSection(
          title: l10n.search_filters_engagement,
          summary: summary((f) => f is MinRepliesFilter || f is MinFavesFilter || f is MinRetweetsFilter),
          children: [_engagementFields(l10n)],
        ),
        FilterSection(
          title: l10n.search_filters_period,
          summary: summary((f) => f is SinceFilter || f is UntilFilter),
          children: [_periodFields(l10n)],
        ),
      ],
    );
  }

  String _languageSummary(BuildContext context) {
    final l10n = L10n.of(context);
    return switch (filters.language) {
      LanguageChoice.all => l10n.search_filters_all_languages,
      LanguageChoice.mine => l10n.search_filters_in_my_language(languageName(appSearchLanguage())),
      LanguageChoice.other => languageName(filters.otherLanguage),
    };
  }

  List<Widget> _wordFields(L10n l10n) => [
        FilterTextField(
            label: l10n.search_filters_any_words,
            value: filters.anyWords.join(' '),
            onChanged: (text) => onChanged(filters.copyWith(anyWords: splitWords(text)))),
        FilterTextField(
            label: l10n.search_filters_none_words,
            value: filters.noneWords.join(' '),
            onChanged: (text) => onChanged(filters.copyWith(noneWords: splitWords(text, prefix: '-')))),
        FilterTextField(
            label: l10n.search_filters_hashtags,
            value: filters.hashtags.join(' '),
            onChanged: (text) => onChanged(filters.copyWith(hashtags: splitWords(text, prefix: '#')))),
      ];

  List<Widget> _accountFields(L10n l10n) => [
        AccountsField(
            label: l10n.search_filters_from_accounts,
            accounts: filters.fromAccounts,
            onChanged: (accounts) => onChanged(filters.copyWith(fromAccounts: accounts))),
        AccountsField(
            label: l10n.search_filters_to_accounts,
            accounts: filters.toAccounts,
            onChanged: (accounts) => onChanged(filters.copyWith(toAccounts: accounts))),
        AccountsField(
            label: l10n.search_filters_mentions,
            accounts: filters.mentions,
            onChanged: (accounts) => onChanged(filters.copyWith(mentions: accounts))),
      ];

  Widget _engagementFields(L10n l10n) {
    Widget count(String label, int? value, SearchFilters Function(int?) apply) => Expanded(
          child: FilterTextField(
            label: label,
            value: value?.toString() ?? '',
            keyboardType: TextInputType.number,
            onChanged: (text) => onChanged(apply(int.tryParse(text.trim()))),
          ),
        );

    return Row(spacing: 8, children: [
      count(l10n.replies, filters.minReplies, (value) => filters.copyWith(minReplies: () => value)),
      count(l10n.search_filters_likes, filters.minFaves, (value) => filters.copyWith(minFaves: () => value)),
      count(l10n.reposts, filters.minRetweets, (value) => filters.copyWith(minRetweets: () => value)),
    ]);
  }

  Widget _periodFields(L10n l10n) => Row(spacing: 8, children: [
        Expanded(
            child: FilterDateField(
                label: l10n.search_filters_since,
                value: filters.since,
                onChanged: (date) => onChanged(filters.copyWith(since: () => date)))),
        Expanded(
            child: FilterDateField(
                label: l10n.search_filters_until,
                value: filters.until,
                onChanged: (date) => onChanged(filters.copyWith(until: () => date)))),
      ]);
}

class _LanguageFilter extends StatelessWidget {
  final SearchFilters filters;
  final ValueChanged<SearchFilters> onChanged;

  const _LanguageFilter({required this.filters, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      FilterChoices(
        labels: {
          LanguageChoice.all: l10n.all,
          LanguageChoice.mine: l10n.search_filters_my_language,
          LanguageChoice.other: l10n.search_filters_other_language,
        },
        chosen: filters.language,
        onChosen: (language) => onChanged(filters.copyWith(language: language)),
      ),
      if (filters.language == LanguageChoice.mine)
        Text(l10n.search_filters_my_language_hint(languageName(appSearchLanguage())),
            style: Theme.of(context).textTheme.bodySmall),
      if (filters.language == LanguageChoice.other)
        DropdownMenu<String>(
          expandedInsets: EdgeInsets.zero,
          inputDecorationTheme: filterFieldTheme(context),
          label: Text(l10n.language),
          initialSelection: filters.otherLanguage,
          dropdownMenuEntries: searchLanguages
              .map((code) => DropdownMenuEntry(value: code, label: languageName(code)))
              .sortedByLabel(),
          onSelected: (code) => code == null ? null : onChanged(filters.copyWith(otherLanguage: code)),
        ),
    ]);
  }
}

extension on Iterable<DropdownMenuEntry<String>> {
  List<DropdownMenuEntry<String>> sortedByLabel() =>
      toList()..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
}

class _ContentFilters extends StatelessWidget {
  final SearchFilters filters;
  final ValueChanged<SearchFilters> onChanged;

  const _ContentFilters({required this.filters, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      ContentFilterField(
        label: l10n.replies,
        value: filters.replies,
        onChanged: (value) => onChanged(filters.copyWith(replies: value)),
      ),
      ContentFilterField(
        label: l10n.search_filters_links,
        value: filters.links,
        onChanged: (value) => onChanged(filters.copyWith(links: value)),
      ),
      LabeledFilter(
        label: l10n.media,
        child: FilterChoices(
          labels: {
            MediaFilter.all: l10n.all,
            MediaFilter.images: l10n.search_filters_images,
            MediaFilter.videos: l10n.videos,
          },
          chosen: filters.media,
          onChosen: (media) => onChanged(filters.copyWith(media: media)),
        ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.include_retweets),
        value: filters.reposts,
        onChanged: (value) => onChanged(filters.copyWith(reposts: value)),
      ),
    ]);
  }
}
