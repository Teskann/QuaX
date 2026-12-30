import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/community/_about.dart';
import 'package:quax/community/_header.dart';
import 'package:quax/community/community.dart';
import 'package:quax/community/community_model.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/timeline_pagination.dart';
import 'package:quax/tweet/timeline_tweet_list.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/banner_page_skeleton.dart';
import 'package:quax/ui/header_banner.dart';
import 'package:quax/ui/kept_alive.dart';
import 'package:quax/ui/loaded_page.dart';
import 'package:quax/ui/page_tab_bar.dart';

class CommunityScreenArguments {
  final String id;
  final bool showAbout;

  CommunityScreenArguments(this.id, {this.showAbout = false});
}

void openCommunity(BuildContext context, String id, {bool showAbout = false}) =>
    Navigator.pushNamed(context, routeCommunity, arguments: CommunityScreenArguments(id, showAbout: showAbout));

// One tab per ranking, then About
final _tabCount = CommunityRanking.values.length + 1;

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)!.settings.arguments as CommunityScreenArguments;

    return LoadedPage<Community>(
      create: () => CommunityModel(args.id),
      skeleton: BannerPageSkeleton(detailLines: 1, tabs: _tabCount),
      errorPrefix: (l10n) => l10n.unable_to_load_the_community,
      builder: (_, community) => _CommunityBody(community: community, showAbout: args.showAbout),
    );
  }
}

class _CommunityBody extends StatefulWidget {
  final Community community;
  final bool showAbout;

  const _CommunityBody({required this.community, required this.showAbout});

  @override
  State<_CommunityBody> createState() => _CommunityBodyState();
}

class _CommunityBodyState extends State<_CommunityBody> {
  late final Map<CommunityRanking, TimelinePagination> _paginations = {
    for (final ranking in CommunityRanking.values)
      ranking: TimelinePagination(
        (cursor) => Twitter.getCommunityTweets(widget.community.id, cursor: cursor, ranking: ranking),
      ),
  };

  @override
  void dispose() {
    for (final pagination in _paginations.values) {
      pagination.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final community = widget.community;

    return DefaultTabController(
      length: _tabCount,
      initialIndex: widget.showAbout ? _tabCount - 1 : 0,
      child: ExtendedNestedScrollView(
        onlyOneScrollInBody: true,
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          BannerAppBar(name: community.name, bannerUrl: community.bannerUrl, innerBoxIsScrolled: innerBoxIsScrolled),
          SliverToBoxAdapter(child: CommunityHeader(community: community)),
          SliverPersistentHeader(pinned: true, delegate: _TabBarHeader(_tabBar(context))),
        ],
        body: TweetContextScope(
          child: TabBarView(
            children: [
              for (final pagination in _paginations.values) KeptAlive(child: TimelineTweetList(pagination: pagination)),
              CommunityAbout(community: community),
            ],
          ),
        ),
      ),
    );
  }

  FullWidthTabBar _tabBar(BuildContext context) {
    final l10n = L10n.of(context);
    return FullWidthTabBar(
      names: [for (final ranking in CommunityRanking.values) _rankingName(l10n, ranking), l10n.community_about],
    );
  }

  String _rankingName(L10n l10n, CommunityRanking ranking) => switch (ranking) {
    CommunityRanking.top => l10n.search_tab_top,
    CommunityRanking.latest => l10n.search_tab_latest,
    CommunityRanking.likes => l10n.search_filters_likes,
  };
}

class _TabBarHeader extends SliverPersistentHeaderDelegate {
  final FullWidthTabBar tabBar;

  _TabBarHeader(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      Material(color: Theme.of(context).colorScheme.surface, child: tabBar);

  @override
  bool shouldRebuild(_TabBarHeader oldDelegate) => tabBar != oldDelegate.tabBar;
}
