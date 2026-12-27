import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/tweet/unavailable_tweet.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/paging.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

class StatusScreenArguments {
  final String id;
  final String? username;
  final int initialMediaIndex;
  final bool openMediaFullScreen;
  final TweetWithCard? initialTweet;

  StatusScreenArguments(
      {required this.id,
      required this.username,
      this.initialMediaIndex = 0,
      this.openMediaFullScreen = false,
      this.initialTweet});

  @override
  String toString() {
    return 'StatusScreenArguments{id: $id, username: $username}';
  }
}

class StatusScreen extends StatelessWidget {
  const StatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)!.settings.arguments as StatusScreenArguments;

    return _StatusScreen(
        username: args.username,
        id: args.id,
        initialMediaIndex: args.initialMediaIndex,
        openMediaFullScreen: args.openMediaFullScreen,
        initialTweet: args.initialTweet);
  }
}

class _StatusScreen extends StatefulWidget {
  final String? username;
  final String id;
  final int initialMediaIndex;
  final bool openMediaFullScreen;
  final TweetWithCard? initialTweet;

  const _StatusScreen(
      {required this.username,
      required this.id,
      this.initialMediaIndex = 0,
      this.openMediaFullScreen = false,
      this.initialTweet});

  @override
  _StatusScreenState createState() => _StatusScreenState();
}

class _StatusScreenState extends State<_StatusScreen> {
  late final CursorPagingController<String, TweetChain> _paging;
  PagingController<int, TweetChain> get _pagingController => _paging.pagingController;
  final _scrollController = AutoScrollController();

  final _seenAlready = <String>{};
  bool _firstLoadStarted = false;

  @override
  void initState() {
    super.initState();

    _paging = CursorPagingController<String, TweetChain>(_fetchPage);
    // While the instant preview is shown the PagedListView isn't mounted, so we
    // rebuild to swap it in as soon as the first page (or an error) arrives.
    _pagingController.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _pagingController.removeListener(_onControllerChanged);
    _paging.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  bool get _showingPreview {
    final state = _pagingController.value;
    return widget.initialTweet != null && !state.hasFetched && state.error == null;
  }

  void _maybeStartFirstLoad() {
    if (_firstLoadStarted) return;
    final state = _pagingController.value;
    if (state.hasFetched || state.error != null) return;
    _firstLoadStarted = true;
    // Deferred: we're called from build() and fetchNextPage() mutates the
    // controller synchronously, which would setState() mid-build via our listener.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pagingController.fetchNextPage();
    });
  }

  void _scrollToFocalTweet(List<TweetChain> chains) {
    // Find the chain holding the opened tweet. Ancestors arrive as earlier
    // chains, so index 0 means there's nothing above it (a top-level tweet,
    // already at the top) — leave the view and highlight alone.
    final index = chains.indexWhere((c) => c.tweets.any((t) => t.idStr == widget.id));
    if (index <= 0) return;
    // Defer one frame: the instant preview is still on screen here; the
    // PagedListView (and its scroll controller) only mounts after the rebuild
    // triggered by the new items. scrollToIndex then handles lazy-list scrolling.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_scrollController.hasClients) return;
      await _scrollController.scrollToIndex(index, preferPosition: AutoScrollPosition.begin);
      await _scrollController.highlight(index);
    });
  }

  void _openFocalTweetMedia(List<TweetChain> chains) {
    final focal = chains.expand((chain) => chain.tweets).firstWhereOrNull((t) => t.idStr == widget.id);
    final tweet = focal?.retweetedStatusWithCard ?? focal;
    final media = tweet?.extendedEntities?.media;
    if (tweet == null || media == null || media.isEmpty) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }

      Navigator.push(
          context,
          MediaViewRoute(
              builder: (context) => TweetMediaView(
                  initialIndex: widget.initialMediaIndex.clamp(0, media.length - 1),
                  media: media,
                  username: tweet.user?.screenName ?? widget.username ?? '',
                  tweetId: tweet.idStr)));
    });
  }

  Future<CursorPage<String, TweetChain>> _fetchPage(String? cursor) async {
    var result = await Twitter.getTweet(widget.id, cursor: cursor);

    // Cursor didn't advance on a later page -> nothing new, drop the page.
    if (cursor != null && result.cursorBottom == cursor) {
      return (items: const <TweetChain>[], nextCursor: null);
    }

    // Twitter sometimes sends the original replies with all pages, so we need to manually exclude ones that we've already seen
    var chains = result.chains.skipWhile((element) => _seenAlready.contains(element.id)).toList();

    for (var chain in chains) {
      _seenAlready.add(chain.id);
    }

    // On the first page (null cursor), anchor the view on the opened tweet.
    if (cursor == null) {
      _scrollToFocalTweet(chains);

      if (widget.openMediaFullScreen) {
        _openFocalTweetMedia(chains);
      }
    }

    // No new tweets returned, or the cursor doesn't advance -> stop pagination.
    final next = result.cursorBottom;
    final stop = chains.isEmpty || next == null || next == cursor;
    return (items: chains, nextCursor: stop ? null : next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: TweetContextScope(
        child: _showingPreview ? _buildPreview(context) : _buildConversation(context),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    _maybeStartFirstLoad();
    var tweet = widget.initialTweet!;
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      children: [
        TweetConversation(
          id: tweet.idStr!,
          tweets: [tweet],
          username: null,
          isPinned: false,
          openedId: widget.id,
          articleLoading: true,
          initialMediaIndex: widget.initialMediaIndex,
        ),
        const TweetSeparator(),
        const NextTweetsSkeleton(),
      ],
    );
  }

  Widget _buildConversation(BuildContext context) {
    return PagingListener<int, TweetChain>(
      controller: _pagingController,
      builder: (context, state, fetchNextPage) => PagedListView<int, TweetChain>.separated(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        state: state,
        fetchNextPage: fetchNextPage,
        separatorBuilder: (_, _) => const TweetSeparator(),
        scrollController: _scrollController,
        shrinkWrap: true,
        builderDelegate: pagedBuilderDelegate(
          itemBuilder: (context, chain, index) {
            return AutoScrollTag(
              key: ValueKey(chain.id),
              controller: _scrollController,
              index: index,
              builder: (context, highlight) => _Highlighted(
                highlight: highlight,
                child: chain.id == widget.id && (chain.tweets.single.isTombstone ?? false)
                  ? _buildUnavailable(chain.tweets.single.text)
                  : TweetConversation(
                      id: chain.id,
                      tweets: chain.tweets,
                      username: null,
                      isPinned: chain.isPinned,
                      openedId: widget.id,
                      initialMediaIndex: chain.id == widget.id ? widget.initialMediaIndex : 0),
              ),
            );
          },
          firstPageSkeleton: const LoadingSkeleton(child: TweetsSkeleton()),
          newPageSkeleton: const NextTweetsSkeleton(),
          firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_tweet,
          newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_replies,
          onRetry: fetchNextPage,
          empty: _buildUnavailable(null),
        ),
      ),
    );
  }

  /// The opened post, which X does not show. Its author is known when it was opened from a link or a quote
  Widget _buildUnavailable(String? reason) =>
      UnavailableTweetCard(reason: reason, screenName: widget.username, id: widget.id);
}

/// Covers [child] with a light tint while [highlight] runs.
class _Highlighted extends StatelessWidget {
  final Animation<double> highlight;
  final Widget child;

  const _Highlighted({required this.highlight, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBoxTransition(
    position: DecorationPosition.foreground,
    decoration: DecorationTween(
      begin: const BoxDecoration(),
      end: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15)),
    ).animate(highlight),
    child: child,
  );
}
