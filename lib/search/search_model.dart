import 'package:flutter_triple/flutter_triple.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/community/community.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/profile/media_grid/media_grid_items/media_grid_item.dart';
import 'package:quax/search/search_filters.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/paging.dart';

/// The last search sent to X.
class SentQuery extends Store<String> {
  SentQuery(super.initialState);
}

/// Holds the paging controller and loader for one tab of the tweet search
/// (Top / Latest). The query string is mutable — [updateQuery] swaps it in and
/// refreshes the controller so the next page request hits the new query.
class SearchTweetsPagination {
  final TweetFeedController feed = TweetFeedController();
  final String product;
  String _query;

  SearchTweetsPagination({required this.product, String initialQuery = ''}) : _query = initialQuery;

  Future<TweetPageResult> loadPage(String? cursor) async {
    if (_query.isEmpty) {
      return (chains: <TweetChain>[], nextCursor: null);
    }
    final result = await _searchTyped(_query, product: product, cursor: cursor);
    final error = result.error;
    if (error != null) {
      feed.partialError.value = PagingError(_typedSearchError(error), StackTrace.current);
    } else if (cursor == null) {
      feed.partialError.value = null;
    }
    return (chains: result.chains, nextCursor: result.cursorBottom);
  }

  void updateQuery(String newQuery) {
    if (newQuery == _query) return;
    _query = newQuery;
    feed.controller.refresh();
  }

  void dispose() {
    feed.dispose();
  }
}

typedef SearchPageFetcher<T> = Future<CursorPage<String, T>> Function(String query, String? cursor);

/// A paged list of search results whose query can change, like the Media tab.
class SearchPagination<T> {
  late final CursorPagingController<String, T> _paging = CursorPagingController(_loadPage);
  final SearchPageFetcher<T> _fetch;
  String _query;

  SearchPagination(this._fetch, {String initialQuery = ''}) : _query = initialQuery;

  PagingController<int, T> get pagingController => _paging.pagingController;

  Future<CursorPage<String, T>> _loadPage(String? cursor) async {
    if (_query.isEmpty) {
      return (items: <T>[], nextCursor: null);
    }
    return _fetch(_query, cursor);
  }

  void updateQuery(String newQuery) {
    if (newQuery == _query) return;
    _query = newQuery;
    _paging.pagingController.refresh();
  }

  void dispose() {
    _paging.dispose();
  }
}

class SearchMediaPagination extends SearchPagination<MediaGridItem> {
  SearchMediaPagination({super.initialQuery}) : super(_loadMedia);

  static Future<CursorPage<String, MediaGridItem>> _loadMedia(String query, String? cursor) async {
    final result = await _searchTyped(query, product: 'Media', cursor: cursor);
    return mediaPageFromStatus(result, cursor);
  }
}

/// Searches [query] as the user typed it: when X refuses to run it, the query is at fault, not QuaX.
Future<TweetStatus> _searchTyped(String query, {required String product, String? cursor}) async {
  try {
    return await Twitter.searchTweets(query, product: product, cursor: cursor);
  } on XApiError catch (error, stackTrace) {
    Error.throwWithStackTrace(_typedSearchError(error), stackTrace);
  }
}

Object _typedSearchError(XApiError error) => error.isRejectedSearch ? RejectedSearchException(error) : error;

class SearchCommunitiesPagination extends SearchPagination<Community> {
  SearchCommunitiesPagination({super.initialQuery})
      : super((query, cursor) => Twitter.searchCommunities(query, cursor: cursor));
}

class SearchListsPagination extends SearchPagination<XList> {
  SearchListsPagination({super.initialQuery}) : super((query, cursor) => Twitter.searchLists(query, cursor: cursor));
}

/// The people found for a search.
class SearchUsersModel extends Store<List<UserWithExtra>> {
  SearchUsersModel() : super([]) {
    // Until the first search
    setLoading(true);
  }

  String? _query;
  bool _failed = false;

  /// Loads the people found for [query], unless they are already loaded.
  Future<void> load(String query) async {
    if (query == _query && !_failed) return;
    _query = query;
    await reload();
  }

  /// Loads the people found for the last query again.
  Future<void> reload() async {
    final query = _query ?? '';
    _failed = false;
    // The people of the last query would show until the new ones load
    setLoading(true);
    await execute(() => _search(query));
  }

  Future<List<UserWithExtra>> _search(String query) async {
    if (query.isEmpty) return [];
    try {
      return await Twitter.searchUsers(query);
    } catch (_) {
      // A search replaced meanwhile does not count
      if (query == _query) _failed = true;
      rethrow;
    }
  }
}

class SearchFiltersModel extends Store<SearchFilters> {
  SearchFiltersModel([super.initialState = SearchFilters.none]);

  void set(SearchFilters filters) => update(filters);

  void remove(ActiveFilter filter) => update(state.without(filter));
}
