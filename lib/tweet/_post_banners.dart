import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/status.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/ui/dates.dart';

const _badgeIconSize = 14.0;

class RepostBanner extends StatelessWidget {
  final TweetWithCard repost;

  const RepostBanner({super.key, required this.repost});

  @override
  Widget build(BuildContext context) => PostBanner(
    icon: Icons.repeat,
    onTap: () => Navigator.pushNamed(context, routeProfile,
        arguments: ProfileScreenArguments.fromScreenName(repost.user!.screenName!, null)),
    children: [
      TextSpan(
          text: L10n.of(context)
              .this_tweet_user_name_retweeted(repost.user!.name!, createRelativeDate(repost.createdAt!)))
    ],
  );
}

class ReplyBanner extends StatelessWidget {
  final TweetWithCard reply;

  const ReplyBanner({super.key, required this.reply});

  void _openRepliedTweet(BuildContext context) {
    final replyToId = reply.inReplyToStatusIdStr;
    if (replyToId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(L10n.of(context).sorry_the_replied_tweet_could_not_be_found)));
      return;
    }
    Navigator.pushNamed(context, routeStatus,
        arguments: StatusScreenArguments(id: replyToId, username: reply.inReplyToScreenName));
  }

  @override
  Widget build(BuildContext context) => PostBanner(
    icon: Icons.reply,
    onTap: () => _openRepliedTweet(context),
    children: [
      TextSpan(text: '${L10n.of(context).replying_to} '),
      TextSpan(text: '@${reply.inReplyToScreenName}', style: const TextStyle(fontWeight: FontWeight.bold)),
    ],
  );
}

/// A line above a post, with [icon] over the avatar.
class PostBanner extends StatelessWidget {
  final Function()? onTap;
  final IconData icon;
  final Iterable<InlineSpan> children;

  const PostBanner({super.key, this.onTap, required this.icon, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      child: InkWell(
        onTap: onTap,
        child: Container(
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsetsDirectional.only(start: postTextStart - postAvatarGap - _badgeIconSize, end: postSideGap),
          child: RichText(
            text: TextSpan(style: theme.textTheme.bodySmall!.copyWith(color: color), children: [
              WidgetSpan(
                  child: Icon(icon, size: _badgeIconSize, color: color),
                  alignment: PlaceholderAlignment.middle),
              const WidgetSpan(child: SizedBox(width: postAvatarGap)),
              ...children
            ]),
          ),
        ),
      ),
    );
  }
}
