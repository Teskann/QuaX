import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/feed_refresh_controller.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/refresh/background_refresh_error_cards.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:quax/group/unrelated_tweets_warning.dart';
import 'package:quax/release_notes/release_notes_banner.dart';
import 'package:quax/release_notes/release_notes_model.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/top_item.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton.dart';

/// How close to the bottom of the list the next page starts loading, in posts.
const _loadMoreAhead = 5;

const double _postsTopPadding = 4;

/// The list of a feed: its cache on screen, rebuilt by a pull, which first refreshes a part of the feed.
class FeedTweetList extends StatefulWidget {
  final ShownFeedModel model;
  final String emptyMessage;

  /// The post to open the list on, when the user keeps the feed position.
  final String? initialTopItem;
  final ValueChanged<String>? onTopItemChanged;

  const FeedTweetList({
    super.key,
    required this.model,
    required this.emptyMessage,
    this.initialTopItem,
    this.onTopItemChanged,
  });

  @override
  State<FeedTweetList> createState() => _FeedTweetListState();
}

class _FeedTweetListState extends State<FeedTweetList> {
  final GlobalKey<RefreshIndicatorState> _refreshKey = GlobalKey<RefreshIndicatorState>();
  final GlobalKey _aboveKey = GlobalKey();
  final GlobalKey _belowKey = GlobalKey();
  final GlobalKey _viewportKey = GlobalKey();
  final GlobalKey _topEdgeKey = GlobalKey();
  // The same widget for the same post, so that a page that loads does not rebuild the posts on screen
  final Expando<Widget> _posts = Expando();
  // A new key at each move of the anchor: the list kept would correct the scroll with the offsets of its old children
  Key _centerKey = UniqueKey();
  FeedRefreshController? _refreshController;
  FeedScrollController? _scrollController;

  /// Index of the post laid out first, the newer ones above it built only once scrolled to.
  int _anchor = 0;
  bool _anchorPlaced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scrollController = context.read<FeedScrollController?>();
    if (!identical(scrollController, _scrollController)) {
      _scrollController?.unregister(_scrollListToTop);
      _scrollController = scrollController?..register(_scrollListToTop);
    }
    final refreshController = context.read<FeedRefreshController?>();
    if (!identical(refreshController, _refreshController)) {
      _refreshController?.unregister(_showRefresh);
      _refreshController = refreshController?..register(_showRefresh);
    }
  }

  @override
  void dispose() {
    _refreshController?.unregister(_showRefresh);
    _scrollController?.unregister(_scrollListToTop);
    super.dispose();
  }

  /// Lays the list out from post [index], under a new center key.
  void _moveAnchor(int index) => setState(() {
    _anchor = index;
    _centerKey = UniqueKey();
  });

  /// A list opened on the post kept that never went back to the top jumps there. Tells whether it scrolled the list.
  Future<bool> _scrollListToTop() async {
    if (_anchor == 0) return false;
    await _jumpToTop();
    return true;
  }

  ScrollController? get _inner {
    final inner = PrimaryScrollController.maybeOf(context);
    return inner != null && inner.hasClients ? inner : null;
  }

  /// Lays the list out from its newest post again, without moving it.
  void _layOutFromTop() {
    final edge = _topEdgeKey.currentContext?.findRenderObject();
    final inner = _inner;
    if (_anchor == 0 || edge is! RenderSliver || inner == null) return;
    final pixels = inner.position.pixels;
    _moveAnchor(0);
    // Set without a scroll, which would move the floating bar of the feed's NestedScrollView
    inner.position.correctPixels(pixels + edge.constraints.precedingScrollExtent);
  }

  /// Lays the list out from its newest post again once scrolled to its top, so that scrolling back up animates.
  void _layOutFromTopOnceThere(ScrollMetrics metrics) {
    final edge = _topEdgeKey.currentContext?.findRenderObject();
    if (edge is RenderSliver && metrics.pixels <= -edge.constraints.precedingScrollExtent) _layOutFromTop();
  }

  Future<void> _jumpToTop() async {
    if (_anchor != 0) {
      _moveAnchor(0);
      // The top of the list moves with the anchor
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final controller = _scrollController;
    if (controller != null && controller.hasClients) controller.jumpTo(0);
  }

  Future<void> _showRefresh() async => _refreshKey.currentState?.show();

  Future<void> _rebuildFromCache() async {
    final releaseNotes = context.read<ReleaseNotesModel?>();
    await widget.model.rebuild();
    releaseNotes?.hide();
  }

  /// Refreshes the part of the feed that needs it most, then shows the newest post at the top, or the error above it.
  Future<void> _pull() async {
    final answered = await context.read<BackgroundRefreshModel?>()?.refreshFeed(widget.model.feed.hashes) ?? true;
    if (!mounted) return;
    await _rebuildFromCache();
    if (!mounted) return;
    await _jumpToTop();
    if (!answered) await _showErrorCards();
  }

  Future<void> _showErrorCards() async {
    await WidgetsBinding.instance.endOfFrame;
    final inner = mounted ? _inner : null;
    inner?.jumpTo(inner.position.minScrollExtent);
  }

  bool _onScrollEnd(ScrollEndNotification notification) {
    if (notification.depth != 0) return false;
    _layOutFromTopOnceThere(notification.metrics);
    _reportTopItemLater();
    return false;
  }

  /// Tells the post at the top once the list is laid out.
  void _reportTopItemLater() {
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (widget.onTopItemChanged == null || viewport is! RenderBox) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reportTopItem(viewport));
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _reportTopItem(RenderBox viewport) {
    if (!mounted || !viewport.attached) return;
    final index = topItemIndex(
      viewport: viewport,
      anchor: _anchor,
      above: _aboveKey.currentContext?.findRenderObject(),
      below: _belowKey.currentContext?.findRenderObject(),
    );
    final posts = widget.model.feed.shown;
    if (index != null && index < posts.length) widget.onTopItemChanged?.call(posts[index].tweets.first.idStr!);
  }

  @override
  Widget build(BuildContext context) {
    return ScopedBuilder<ShownFeedModel, ShownFeedView>(
      store: widget.model,
      onState: (context, view) => FadeFromSkeleton(loading: view.feed.shown.isEmpty, child: _content(view)),
    );
  }

  Widget _content(ShownFeedView view) {
    // The list opens once it is built from the cache
    if (view.feed.generation == 0) return const TweetsSkeletonPage();
    _placeAnchorOnce(view.feed.shown);
    return RefreshIndicator(
      key: _refreshKey,
      onRefresh: _pull,
      child: NotificationListener<ScrollEndNotification>(onNotification: _onScrollEnd, child: _scrollView(view)),
    );
  }

  /// Opens the list on the post kept, or at the top when it is no longer listed.
  void _placeAnchorOnce(List<TweetChain> posts) {
    if (_anchorPlaced) return;
    _anchorPlaced = true;
    _anchor = max(0, posts.indexWhere((chain) => chain.tweets.first.idStr == widget.initialTopItem));
  }

  Widget _scrollView(ShownFeedView view) {
    final posts = view.feed.shown;
    if (posts.isEmpty) {
      return _EmptyFeed(view: view, chunks: widget.model.chunks, emptyMessage: widget.emptyMessage);
    }
    // The list can shrink before the anchor is reset
    final anchor = _anchor < posts.length ? _anchor : 0;
    final warnUnrelated =
        view.hasUnrelatedPosts &&
        !(PrefService.of(context).get<bool>(optionDisableWarningsForUnrelatedPostsInFeed) ?? false);
    final top = [
      if (warnUnrelated) const SliverToBoxAdapter(child: UnrelatedTweetsWarning()),
      const SliverToBoxAdapter(child: ReleaseNotesBanner()),
      // Above the newest post only, so that the list keeps its heights when laid out from another post
      const SliverToBoxAdapter(child: SizedBox(height: _postsTopPadding)),
    ];
    return CustomScrollView(
      key: _viewportKey,
      // Everything before the center is laid out above it: the cards of errors show up without moving the posts
      center: _centerKey,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(child: BackgroundRefreshErrorCards(chunks: widget.model.chunks)),
        if (anchor > 0) ...[
          SliverToBoxAdapter(key: _topEdgeKey),
          ...top,
          SliverList.builder(
            key: _aboveKey,
            itemCount: anchor,
            itemBuilder: (context, index) => _post(posts, anchor - 1 - index),
          ),
        ],
        SliverMainAxisGroup(
          key: _centerKey,
          slivers: [
            if (anchor == 0) ...top,
            SliverPadding(
              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
              sliver: SliverList.builder(
                key: _belowKey,
                itemCount: posts.length - anchor + 1,
                itemBuilder: (context, index) => _below(view, anchor + index),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// The post at [index], or the bottom of the list past the last one.
  Widget _below(ShownFeedView view, int index) {
    final posts = view.feed.shown;
    if (index >= posts.length - _loadMoreAhead && view.feed.hasMore && view.bottomError == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.model.loadMore());
    }
    if (index < posts.length) return _post(posts, index);
    return _BottomOfFeed(view: view, onRetry: widget.model.loadMore);
  }

  Widget _post(List<TweetChain> posts, int index) => Column(
    children: [_conversation(posts[index]), if (index < posts.length - 1) const TweetSeparator()],
  );

  Widget _conversation(TweetChain chain) =>
      _posts[chain] ??= TweetConversation(id: chain.id, tweets: chain.tweets, username: null, isPinned: chain.isPinned);
}

/// The loading or the error of the next page, at the bottom of the list.
class _BottomOfFeed extends StatelessWidget {
  final ShownFeedView view;
  final VoidCallback onRetry;

  const _BottomOfFeed({required this.view, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final error = view.bottomError;
    if (error != null) {
      return ErrorCard(
        error: error,
        stackTrace: null,
        prefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
        onRetry: onRetry,
      );
    }
    return view.loadingMore
        ? const Column(children: [TweetSeparator(), NextTweetsSkeleton()])
        : const SizedBox.shrink();
  }
}

/// An empty list: the errors of the refresh, or the loading while a chunk loads, or a message.
class _EmptyFeed extends StatelessWidget {
  final ShownFeedView view;
  final List<FeedChunk> chunks;
  final String emptyMessage;

  const _EmptyFeed({required this.view, required this.chunks, required this.emptyMessage});

  @override
  Widget build(BuildContext context) {
    final refresh = context.read<BackgroundRefreshModel?>();
    if (refresh == null) return _content(context, const BackgroundRefreshState());
    return ScopedBuilder<BackgroundRefreshModel, BackgroundRefreshState>(
      // The builder keeps its content until the store changes, even for other chunks
      key: ValueKey(view.feed.hashes.join()),
      store: refresh,
      onState: (context, state) => _content(context, state),
    );
  }

  Widget _content(BuildContext context, BackgroundRefreshState refresh) {
    final hashes = view.feed.hashes;
    final failed =
        refresh.guestError != null || refresh.accountErrors.isNotEmpty || hashes.any(refresh.chunkErrors.containsKey);
    final loading = refresh.toLoad?.any(hashes.contains) ?? true;
    final message = hashes.any(refresh.awaitingPull.contains)
        ? L10n.of(context).pull_down_to_load_the_posts
        : emptyMessage;
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (failed)
          SliverToBoxAdapter(child: BackgroundRefreshErrorCards(chunks: chunks))
        else if (loading)
          const SliverFillRemaining(child: TweetsSkeletonPage())
        else
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(message, textAlign: TextAlign.center),
            ),
          ),
      ],
    );
  }
}
