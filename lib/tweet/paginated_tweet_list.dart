import 'package:material_ui/material_ui.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_refresh_controller.dart';
import 'package:quax/release_notes/release_notes_model.dart';
import 'package:quax/release_notes/release_notes_banner.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/utils/paging.dart';

typedef TweetPageResult = ({List<TweetChain> chains, String? nextCursor});
typedef TweetPageLoader = Future<TweetPageResult> Function(String? cursor);

/// Owns a [CursorPagingController] for cursor-paginated tweet chains, bridging
/// it onto the app's `(chains, nextCursor)` loaders.
///
/// [PagingController] takes its fetch callback at construction, yet several
/// feeds create the controller away from the loader. So the loader lives in a
/// rebindable field that [PaginatedTweetList] sets on mount.
class TweetFeedController {
  late final CursorPagingController<String, TweetChain> _paging;
  TweetPageLoader? _loader;

  /// Error of the last soft refresh when it failed while tweets were shown, kept apart from the paging error so that
  /// it is displayed above the tweets and does not block the next pages
  final ValueNotifier<PagingError?> refreshError = ValueNotifier(null);

  /// Error of the part of the last page that could not be loaded while the rest could, shown above the tweets. Set by
  /// the search
  final ValueNotifier<PagingError?> partialError = ValueNotifier(null);

  TweetFeedController() {
    _paging = CursorPagingController<String, TweetChain>(_fetch);
  }

  PagingController<int, TweetChain> get controller => _paging.pagingController;

  set loader(TweetPageLoader loader) => _loader = loader;

  bool get hasFetched => controller.value.hasFetched;

  List<TweetChain> get items => controller.items;

  Future<CursorPage<String, TweetChain>> _fetch(String? cursor) async {
    final result = await _loader!(cursor);
    final next = result.nextCursor;
    return (items: result.chains, nextCursor: _isLastPage(result.chains, next, cursor) ? null : next);
  }

  // Pagination ends on an empty page, a missing/blank cursor, or a cursor that
  // didn't advance (which would otherwise loop forever).
  bool _isLastPage(List<TweetChain> chains, String? next, String? cursor) =>
      chains.isEmpty || next == null || next.isEmpty || next == cursor;

  /// Reloads the first page and replaces the items in place, *without* resetting
  /// to the first-page spinner the way [PagingController.refresh] does. Used by
  /// pull-to-refresh so the existing tweets stay visible under the indicator.
  Future<void> softRefresh() async {
    final hadNextPage = controller.value.hasNextPage;
    // A next page loaded during the refresh would follow the old first page.
    // Before the first page, the spinner only shows while hasNextPage is true.
    if (hasFetched) controller.value = controller.value.copyWith(hasNextPage: false);
    try {
      final result = await _loader!(null);
      final next = result.nextCursor;
      _paging.replaceFirstPage(result.chains, _isLastPage(result.chains, next, null) ? null : next);
      refreshError.value = null;
    } catch (e, stackTrace) {
      controller.value = controller.value.copyWith(hasNextPage: hadNextPage);
      if (hasFetched) {
        refreshError.value = PagingError(e, stackTrace);
      } else {
        _paging.setError(e, stackTrace);
      }
    }
  }

  void dispose() {
    _paging.dispose();
    refreshError.dispose();
    partialError.dispose();
  }
}

/// Shared paginated tweet list used by the For-you feed, the search, the
/// communities and the lists. Shows the pages of a [TweetFeedController] in a
/// `PagedSliverList`, with error and empty widgets.
///
/// The controller's lifecycle (creation, disposal, cross-mount caching) stays
/// at the call site — this widget only binds the loader.
class PaginatedTweetList extends StatefulWidget {
  final TweetFeedController feed;
  final TweetPageLoader loadPage;
  final String? username;
  final Future<void> Function()? onRefresh;
  final ErrorPrefix firstPageErrorPrefix;
  final ErrorPrefix newPageErrorPrefix;
  final String emptyMessage;

  const PaginatedTweetList({
    super.key,
    required this.feed,
    required this.loadPage,
    required this.username,
    required this.firstPageErrorPrefix,
    required this.newPageErrorPrefix,
    required this.emptyMessage,
    this.onRefresh,
  });

  @override
  State<PaginatedTweetList> createState() => _PaginatedTweetListState();
}

class _PaginatedTweetListState extends State<PaginatedTweetList> {
  final GlobalKey<RefreshIndicatorState> _refreshKey = GlobalKey<RefreshIndicatorState>();
  FeedRefreshController? _refreshController;

  PagingController<int, TweetChain> get _controller => widget.feed.controller;

  @override
  void initState() {
    super.initState();
    widget.feed.loader = widget.loadPage;
    _controller.addListener(_onControllerChanged);
    widget.feed.refreshError.addListener(_onControllerChanged);
    widget.feed.partialError.addListener(_onControllerChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Only feeds that support pull-to-refresh expose their refresh to the app-bar button
    if (widget.onRefresh == null) return;
    final refreshController = _readOrNull<FeedRefreshController>();
    if (!identical(refreshController, _refreshController)) {
      _refreshController?.unregister(_showRefresh);
      _refreshController = refreshController?..register(_showRefresh);
    }
  }

  T? _readOrNull<T>() {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void didUpdateWidget(PaginatedTweetList oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.feed.loader = widget.loadPage;
    if (!identical(oldWidget.feed, widget.feed)) {
      oldWidget.feed.controller.removeListener(_onControllerChanged);
      oldWidget.feed.refreshError.removeListener(_onControllerChanged);
      oldWidget.feed.partialError.removeListener(_onControllerChanged);
      _controller.addListener(_onControllerChanged);
      widget.feed.refreshError.addListener(_onControllerChanged);
      widget.feed.partialError.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    widget.feed.refreshError.removeListener(_onControllerChanged);
    widget.feed.partialError.removeListener(_onControllerChanged);
    _refreshController?.unregister(_showRefresh);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
  }

  // Drives the same RefreshIndicator the user pulls down, so the app-bar refresh
  // button shows the top spinner and runs the soft refresh identically.
  Future<void> _showRefresh() async {
    await _refreshKey.currentState?.show();
  }

  Widget _buildChain(BuildContext context, TweetChain chain) => TweetConversation(
        id: chain.id,
        tweets: chain.tweets,
        username: widget.username,
        isPinned: chain.isPinned,
      );

  /// Soft refresh used by the pull-to-refresh gesture. Runs the caller's
  /// [onRefresh] side effects, then reloads the first page while keeping the
  /// current tweets visible (the RefreshIndicator shows its own small spinner on
  /// top). Awaited so the spinner stays until done.
  Future<void> _handleRefresh() async {
    final releaseNotes = context.read<ReleaseNotesModel?>();
    await widget.onRefresh?.call();
    if (!mounted) return;
    await widget.feed.softRefresh();
    // A successful refresh hides the release notes
    if (widget.feed.refreshError.value == null) {
      releaseNotes?.hide();
    }
  }

  Widget? _errorAbove(PagingError? error, VoidCallback onRetry) => error == null
      ? null
      : ErrorCard(
          error: error.error, stackTrace: error.stackTrace, prefix: widget.firstPageErrorPrefix, onRetry: onRetry);

  // Search results can't be refreshed, so they don't show the release notes
  Widget _releaseNotes() => widget.onRefresh == null ? const SizedBox.shrink() : const ReleaseNotesBanner();

  Widget _wrapWithRefresh(Widget child) {
    if (widget.onRefresh == null) return child;
    return RefreshIndicator(key: _refreshKey, onRefresh: _handleRefresh, child: child);
  }

  @override
  Widget build(BuildContext context) {
    final list = PagingListener<int, TweetChain>(
      controller: _controller,
      builder: (context, state, fetchNextPage) => _scrollView(state, fetchNextPage),
    );

    return _wrapWithRefresh(list);
  }

  Widget _scrollView(PagingState<int, TweetChain> state, NextPageCallback fetchNextPage) => CustomScrollView(
    slivers: [
      SliverToBoxAdapter(
        child: _errorAbove(widget.feed.refreshError.value ?? widget.feed.partialError.value, _showRefresh),
      ),
      SliverToBoxAdapter(child: _releaseNotes()),
      SliverPadding(
        padding: EdgeInsets.only(top: 4, bottom: MediaQuery.of(context).padding.bottom),
        sliver: _pagedList(state, fetchNextPage),
      ),
    ],
  );

  Widget _pagedList(PagingState<int, TweetChain> state, NextPageCallback fetchNextPage) =>
      PagedSliverList<int, TweetChain>(
        state: state,
        fetchNextPage: fetchNextPage,
        addAutomaticKeepAlives: false,
        builderDelegate: PagedChildBuilderDelegate(
          animateTransitions: animationsEnabled(context),
          itemBuilder: (context, chain, index) => _buildChain(context, chain),
          firstPageProgressIndicatorBuilder: (_) => const TweetsSkeletonPage(),
          newPageProgressIndicatorBuilder: (_) => const NextTweetsSkeleton(),
          firstPageErrorIndicatorBuilder: (context, error) => FullPageErrorWidget(
            error: pagingErrorOf(error)?.error,
            stackTrace: pagingErrorOf(error)?.stackTrace,
            prefix: widget.firstPageErrorPrefix,
            onRetry: fetchNextPage,
          ),
          newPageErrorIndicatorBuilder: (context, error) => ErrorCard(
            error: pagingErrorOf(error)?.error,
            stackTrace: pagingErrorOf(error)?.stackTrace,
            prefix: widget.newPageErrorPrefix,
            onRetry: fetchNextPage,
          ),
          noItemsFoundIndicatorBuilder: (context) => Center(child: Text(widget.emptyMessage)),
        ),
      );
}
