import 'package:extended_image/extended_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/community/_header.dart';
import 'package:quax/community/community.dart';
import 'package:quax/community/community_screen.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/_card_frame.dart';

/// The card of a post that shares a community: its banner, its name, its members and a button that opens it.
class CommunityCard extends StatelessWidget {
  static const _bannerAspectRatio = 5 / 2;

  final Community community;
  final bool showBanner;

  const CommunityCard({super.key, required this.community, required this.showBanner});

  @override
  Widget build(BuildContext context) {
    final banner = showBanner ? community.bannerUrl : null;
    final theme = Theme.of(context);
    return CardFrame(
      onTap: () => openCommunity(context, community.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (banner != null)
            AspectRatio(
              aspectRatio: _bannerAspectRatio,
              child: ExtendedImage.network(banner, cache: true, fit: BoxFit.cover),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  community.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                CommunityMembersSummary(community: community, tappable: false),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => openCommunity(context, community.id),
                    child: Text(L10n.of(context).view_community),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
