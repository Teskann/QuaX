import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/saved/saved_filters.dart';
import 'package:quax/saved/stored_post.dart';

class SavedSearch {
  /// Null while the search bar is closed.
  final String? query;
  final SavedFilters filters;

  const SavedSearch({this.query, this.filters = SavedFilters.none});

  bool get isOpen => query != null;

  List<String> get _words => (query ?? '').toLowerCase().split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();

  bool get isFiltering => _words.isNotEmpty || filters != SavedFilters.none;

  /// Equal for two searches that find the same posts.
  Object get criteria => (_words.join(' '), filters);

  List<T> apply<T extends StoredPost>(List<T> posts) {
    if (!isFiltering) return posts;
    final words = _words;
    final active = filters.active;
    return posts.where((post) => active.every((filter) => filter.matches(post)) && post.hasEveryWord(words)).toList();
  }
}

class SavedSearchModel extends Store<SavedSearch> {
  SavedSearchModel() : super(const SavedSearch());

  void open() => update(const SavedSearch(query: ''));

  void close() => update(const SavedSearch());

  void search(String query) => update(SavedSearch(query: query, filters: state.filters));

  void filter(SavedFilters filters) => update(SavedSearch(query: state.query, filters: filters));
}
