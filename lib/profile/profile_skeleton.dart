import 'package:material_ui/material_ui.dart';
import 'package:quax/profile/media_grid/media_grid_skeleton.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/banner_tile.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/ui/skeleton_tabs.dart';
import 'package:quax/utils/urls.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A profile that loads, opened on [tab].
class ProfileSkeleton extends StatelessWidget {
  final ProfileTabs tab;

  const ProfileSkeleton({super.key, required this.tab});

  @override
  Widget build(BuildContext context) => switch (tab) {
    ProfileTabs.media || ProfileTabs.photos => const SkeletonPage(MediaGridSkeleton(), header: _Header(), count: 1),
    ProfileTabs.lists => const SkeletonPage(BannerTileSkeleton(), header: _Header()),
    ProfileTabs.posts || ProfileTabs.postsAndReplies || ProfileTabs.saved =>
      const TweetsSkeletonPage(header: _Header()),
  };
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final bannerHeight = MediaQuery.widthOf(context) / 3;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Bone(height: bannerHeight, width: double.infinity),
            const Padding(padding: EdgeInsets.fromLTRB(16, 48, 16, 8), child: _About()),
            SkeletonTabs(count: profileTabs.length),
          ],
        ),
        Positioned(
          top: bannerHeight - 44,
          left: 16,
          child: CircleAvatar(
            radius: 48,
            backgroundColor: Theme.of(context).colorScheme.surface,
            child: const Bone.circle(size: 88),
          ),
        ),
      ],
    );
  }
}

class _About extends StatelessWidget {
  static const _details = TextStyle(fontSize: 12.5);

  const _About();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(BoneMock.name, style: const TextStyle(fontSize: 20)),
      Text(BoneMock.name, style: const TextStyle(fontSize: 14)),
      const SizedBox(height: 8),
      Text(BoneMock.chars(50), style: const TextStyle(height: 1.4)),
      const SizedBox(height: 8),
      Text(BoneMock.chars(20), style: _details),
      const SizedBox(height: 4),
      Text(BoneMock.chars(24), style: _details),
    ],
  );
}
