import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';
import 'package:quax/tweet/timeline_pagination.dart';

/// The posts of a [TimelinePagination], which reload when pulled down.
class TimelineTweetList extends StatelessWidget {
  final TimelinePagination pagination;

  const TimelineTweetList({super.key, required this.pagination});

  @override
  Widget build(BuildContext context) => PaginatedTweetList(
    feed: pagination.feed,
    loadPage: pagination.loadPage,
    username: null,
    firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
    newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
    emptyMessage: L10n.of(context).no_results,
    onRefresh: () async {},
  );
}
