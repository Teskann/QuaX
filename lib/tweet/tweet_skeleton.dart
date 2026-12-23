import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/tweet_action_display.dart';
import 'package:quax/tweet/tweet_actions.dart';
import 'package:quax/tweet/tweet_card_style.dart';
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

/// The outline of posts, to draw as a skeleton.
class TweetsSkeleton extends StatelessWidget {
  final int count;

  const TweetsSkeleton({super.key, this.count = 8});

  @override
  Widget build(BuildContext context) {
    final color = tweetCardColor(context);
    return Column(
      children: [
        for (var i = 0; i < count; i++) ...[
          // Not a TweetTile, so slow to build that the page would freeze while it opens
          Card(
            color: color,
            child: _TweetSkeleton(textLength: 20 + 25 * (i % 3), hasPhoto: i % 3 == 1),
          ),
          const TweetSeparator(),
        ],
      ],
    );
  }
}

class _TweetSkeleton extends StatelessWidget {
  final int textLength;
  final bool hasPhoto;

  const _TweetSkeleton({required this.textLength, required this.hasPhoto});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ListTile(
        leading: const Bone.circle(size: 48),
        title: Text(BoneMock.name),
        subtitle: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(BoneMock.name, maxLines: 1)),
            const SizedBox(width: 24),
            Flexible(child: Text(BoneMock.date, maxLines: 1, style: Theme.of(context).textTheme.bodySmall)),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
        child: Text(BoneMock.chars(textLength)),
      ),
      if (hasPhoto)
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: AspectRatio(aspectRatio: 16 / 9, child: Bone(uniRadius: 8)),
        ),
      const _ActionsSkeleton(),
    ],
  );
}

/// The buttons the user chose to show under each post.
class _ActionsSkeleton extends StatelessWidget {
  const _ActionsSkeleton();

  @override
  Widget build(BuildContext context) {
    final actions = parseTweetActions(PrefService.of(context, listen: false).get<String>(optionTweetActions)).enabled;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [for (final action in actions) Icon(tweetActionIcon(action), size: 18)],
      ),
    );
  }
}
