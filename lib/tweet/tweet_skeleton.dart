import 'package:dart_twitter_api/twitter_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A page of posts that loads, under [header].
class TweetsSkeletonPage extends StatelessWidget {
  final Widget? header;

  const TweetsSkeletonPage({super.key, this.header});

  @override
  Widget build(BuildContext context) => SkeletonPage(const TweetsSkeleton(), header: header, count: 1);
}

/// The next posts of a list, while they load.
class NextTweetsSkeleton extends StatelessWidget {
  const NextTweetsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const LoadingSkeleton(child: TweetsSkeleton(count: 2));
}

/// Made-up posts, to draw as a skeleton.
class TweetsSkeleton extends StatelessWidget {
  final int count;

  const TweetsSkeleton({super.key, this.count = 8});

  @override
  Widget build(BuildContext context) => TweetContextScope(
    child: Column(
      children: List.generate(
        count,
        (index) => TweetTile(
          clickable: false,
          tweet: _tweet(textLength: 20 + 25 * (index % 3), hasPhoto: index % 3 == 1),
        ),
      ),
    ),
  );

  TweetWithCard _tweet({required int textLength, required bool hasPhoto}) => TweetWithCard()
    ..idStr = ''
    ..fullText = BoneMock.chars(textLength)
    ..displayTextRange = [0, textLength]
    ..createdAt = DateTime.now()
    ..replyCount = 10
    ..retweetCount = 10
    ..quoteCount = 0
    ..favoriteCount = 100
    ..viewCount = 1000
    ..user = (User()
      ..name = BoneMock.name
      ..screenName = BoneMock.name)
    ..extendedEntities = (Entities()..media = [if (hasPhoto) _photo()]);

  Media _photo() => Media()
    ..type = 'photo'
    ..sizes = (Sizes()
      ..large = (Size()
        ..w = 16
        ..h = 9));
}
