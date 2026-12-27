import 'package:material_ui/material_ui.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/header_banner.dart';
import 'package:quax/ui/skeleton_tabs.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// A page with a banner and posts that loads, such as a community or a list.
class BannerPageSkeleton extends StatelessWidget {
  final int detailLines;
  final int tabs;

  const BannerPageSkeleton({super.key, required this.detailLines, this.tabs = 0});

  @override
  Widget build(BuildContext context) => TweetsSkeletonPage(
    header: Column(
      children: [
        Bone(width: double.infinity, height: BannerAppBar.bannerHeight + MediaQuery.paddingOf(context).top),
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8), child: _details(context)),
        if (tabs > 0) SkeletonTabs(count: tabs),
      ],
    ),
  );

  Widget _details(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(BoneMock.name, style: Theme.of(context).textTheme.headlineSmall)),
          const Padding(padding: EdgeInsets.all(6), child: Bone.circle(size: 36)),
          const SizedBox(width: 6),
          Bone(width: 100, height: 36, borderRadius: BorderRadius.circular(18)),
        ],
      ),
      for (var i = 0; i < detailLines; i++)
        Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(BoneMock.chars(24))),
    ],
  );
}
