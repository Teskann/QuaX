import 'package:material_ui/material_ui.dart';

import 'package:quax/client/client.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/user.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/utils/paging.dart';

class ProfileTweets extends StatefulWidget {
  final UserWithExtra user;
  final String type;
  final bool includeReplies;
  final List<String> pinnedTweets;

  const ProfileTweets({
    super.key,
    required this.user,
    required this.type,
    required this.includeReplies,
    required this.pinnedTweets,
  });

  @override
  State<ProfileTweets> createState() => _ProfileTweetsState();
}

class _ProfileTweetsState extends State<ProfileTweets> with AutomaticKeepAliveClientMixin<ProfileTweets> {
  late final CursorPagingController<String, TweetChain> _paging;

  static const int pageSize = 20;
  int loadTweetsCounter = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _paging = CursorPagingController<String, TweetChain>(_fetchPage);
  }

  @override
  void dispose() {
    _paging.dispose();
    super.dispose();
  }

  void incrementLoadTweetsCounter() {
    ++loadTweetsCounter;
  }

  int getLoadTweetsCounter() {
    return loadTweetsCounter;
  }

  Future<CursorPage<String, TweetChain>> _fetchPage(String? cursor) async {
    var result = await Twitter.getTweets(
      widget.user.idStr!,
      widget.type,
      widget.pinnedTweets,
      cursor: cursor,
      count: pageSize,
      includeReplies: widget.includeReplies,
      getTweetsCounter: getLoadTweetsCounter,
      incrementTweetsCounter: incrementLoadTweetsCounter,
    );

    // Stop on an empty page, or when the cursor doesn't advance (or is gone), keeping the chains.
    // X hands a fresh cursor even with an empty page.
    final next = result.cursorBottom;
    return (items: result.chains, nextCursor: result.chains.isEmpty || next == cursor ? null : next);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final screenName = widget.user.screenName;
    return RefreshIndicator(
      onRefresh: () async => _paging.pagingController.refresh(),
      child: PagedResults<TweetChain>(
        controller: _paging.pagingController,
        itemBuilder: (_, chain) =>
            TweetConversation(id: chain.id, tweets: chain.tweets, username: screenName!, isPinned: chain.isPinned),
        separator: const TweetSeparator(),
        skeleton: const TweetsSkeleton(count: 2),
        firstPageSkeleton: const TweetsSkeletonPage(),
        errorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
        newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
        errorScreenName: screenName,
        emptyMessage: L10n.of(context).could_not_find_any_tweets_by_this_user,
      ),
    );
  }
}
