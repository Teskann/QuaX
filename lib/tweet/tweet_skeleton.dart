import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/attachment_block.dart';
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
    return Column(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const TweetSeparator(),
          // Not a TweetTile, so slow to build that the page would freeze while it opens
          _TweetSkeleton(textLength: 20 + 25 * (i % 3), hasPhoto: i % 3 == 1),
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(postSideGap, postTopGap, postSideGap, 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Bone.circle(size: postAvatarSize),
        const SizedBox(width: postAvatarGap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(BoneMock.name, style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 4),
              Text(BoneMock.chars(textLength), style: postTextStyle),
              if (hasPhoto)
                const Padding(
                  padding: attachmentMargin,
                  child: AspectRatio(aspectRatio: 16 / 9, child: Bone(borderRadius: cardRadius)),
                ),
              const _ActionsSkeleton(),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The buttons the user chose to show under each post.
class _ActionsSkeleton extends StatelessWidget {
  const _ActionsSkeleton();

  @override
  Widget build(BuildContext context) {
    final actions = parseTweetActions(PrefService.of(context, listen: false).get<String>(optionTweetActions)).enabled;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 15, 12, 11),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [for (final action in actions) Icon(tweetActionIcon(action), size: postActionIconSize)],
      ),
    );
  }
}
