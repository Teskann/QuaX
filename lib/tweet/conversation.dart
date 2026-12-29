import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/utils/iterables.dart';

class TweetConversation extends StatelessWidget {
  final String id;
  final String? username;
  final bool isPinned;
  final List<TweetWithCard> tweets;

  /// The post whose page this is.
  final String? openedId;
  final bool articleLoading;
  final int initialMediaIndex;

  const TweetConversation(
      {super.key,
      required this.id,
      required this.username,
      required this.isPinned,
      required this.tweets,
      this.openedId,
      this.articleLoading = false,
      this.initialMediaIndex = 0});

  bool _isOpened(TweetWithCard tweet) => openedId != null && tweet.idStr == openedId;

  /// On the page of a post, the one that starts the conversation is drawn larger than the replies.
  bool _isLarge(TweetWithCard tweet) => openedId != null && tweet.inReplyToStatusIdStr == null;

  @override
  Widget build(BuildContext context) {
    var tiles = <Widget>[];
    var tweets = this.tweets.sorted((a, b) => a.idStr!.compareTo(b.idStr!)).toList(growable: false);

    for (var i = 0; i < tweets.length; i++) {
      tiles.add(TweetTile(
          // A list that changes would otherwise give a post the video of the one it replaces.
          // Unavailable posts have no id, and no state to mix up.
          key: tweets[i].isTombstone == true ? null : ValueKey(tweets[i].idStr),
          tweet: tweets[i],
          currentUsername: username,
          isPinned: isPinned && i == 0,
          tweetOpened: _isOpened(tweets[i]),
          large: _isLarge(tweets[i]),
          articleLoading: articleLoading,
          threadConnectTop: i > 0,
          threadConnectBottom: i < tweets.length - 1,
          initialMediaIndex: tweets[i].idStr == id ? initialMediaIndex : 0));
    }

    return Column(children: tiles);
  }
}
