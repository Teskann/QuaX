import 'package:extended_image/extended_image.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/profile/_profile_metadata.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/share_link_button.dart';
import 'package:quax/ui/pills.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/profile/_lists.dart';
import 'package:quax/profile/_media_grid.dart';
import 'package:quax/profile/_saved.dart';
import 'package:quax/profile/_tweets.dart';
import 'package:quax/profile/profile_skeleton.dart';
import 'package:quax/ui/kept_alive.dart';
import 'package:quax/ui/page_tab_bar.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/search/search.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/sensitive_notice.dart';
import 'package:quax/ui/skeleton_builder.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/urls.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/utils/link_text.dart';
import 'package:quax/utils/rich_text.dart';
import 'package:measure_size/measure_size.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/subscriptions/users_model.dart';

typedef TabTitleBuilder = String Function(BuildContext context);

class NavigationTab {
  final ProfileTabs id;
  final TabTitleBuilder titleBuilder;

  NavigationTab(this.id, this.titleBuilder);
}

final List<NavigationTab> profileTabs = [
  NavigationTab(ProfileTabs.posts, (c) => L10n.of(c).tweets),
  NavigationTab(ProfileTabs.postsAndReplies, (c) => L10n.of(c).replies),
  NavigationTab(ProfileTabs.photos, (c) => L10n.of(c).photos),
  NavigationTab(ProfileTabs.media, (c) => L10n.of(c).videos),
  NavigationTab(ProfileTabs.saved, (c) => L10n.of(c).saved),
  NavigationTab(ProfileTabs.lists, (c) => L10n.of(c).lists),
];

class ProfileScreenArguments {
  final String? id;
  final String? screenName;
  final int? tabIndex;

  ProfileScreenArguments(this.id, this.screenName, this.tabIndex);

  factory ProfileScreenArguments.fromId(String id, int? tabIndex) {
    return ProfileScreenArguments(id, null, tabIndex);
  }

  factory ProfileScreenArguments.fromScreenName(String screenName, int? tabIndex) {
    return ProfileScreenArguments(null, screenName, tabIndex);
  }
}

int _initialTabIndex(BuildContext context, int? requestedTab) {
  final defaultTab = ProfileTabs.values.byName(PrefService.of(context, listen: false).get(optionDefaultProfileTab));
  return requestedTab ?? profileTabs.indexWhere((tab) => tab.id == defaultTab);
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)!.settings.arguments as ProfileScreenArguments;

    return Provider(
        create: (context) {
          final subscriptions = context.read<SubscriptionsModel>();
          return ProfileModel()
            ..observer(onState: (profile) => subscriptions.refreshSubscriptions([profile.user]))
            ..loadProfileByScreenName(args.screenName!);
        },
        child: _ProfileScreen(id: args.id, screenName: args.screenName, tabIndex: args.tabIndex));
  }
}

class _ProfileScreen extends StatelessWidget {
  final String? id;
  final String? screenName;
  final int? tabIndex;

  const _ProfileScreen({required this.id, required this.screenName, required this.tabIndex});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SkeletonBuilder<ProfileModel, Profile>(
        store: context.read<ProfileModel>(),
        onError: (_, error) => FullPageErrorWidget(
          error: error,
          stackTrace: null,
          prefix: (l10n) => l10n.unable_to_load_the_profile,
          screenName: screenName,
          onRetry: () {
            if (id != null) {
              return context.read<ProfileModel>().loadProfileById(id!);
            } else {
              return context.read<ProfileModel>().loadProfileByScreenName(screenName!);
            }
          },
        ),
        onLoading: (_) => ProfileSkeleton(tab: profileTabs[_initialTabIndex(context, tabIndex)].id),
        onState: (_, state) => ProfileScreenBody(profile: state, defaultTabIndex: tabIndex),
      ),
    );
  }
}

class ProfileScreenBody extends StatefulWidget {
  final Profile profile;
  final int? defaultTabIndex;

  const ProfileScreenBody({super.key, required this.profile, required this.defaultTabIndex});

  @override
  State<StatefulWidget> createState() => _ProfileScreenBodyState();
}

class _ProfileScreenBodyState extends State<ProfileScreenBody> with TickerProviderStateMixin {
  static const defaultHeight = 256.12345;

  final GlobalKey<NestedScrollViewState> nestedScrollViewKey = GlobalKey();

  late TabController _tabController;

  bool _showBackToTopButton = false;

  double headerHeight = defaultHeight;
  bool headerResized = false;


  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      var nestedScrollViewState = nestedScrollViewKey.currentState;
      if (nestedScrollViewState == null) {
        return;
      }

      nestedScrollViewState.innerController.addListener(_listen);
    });

    final initialIndex = _initialTabIndex(context, widget.defaultTabIndex);
    _tabController = TabController(length: profileTabs.length, vsync: this, initialIndex: initialIndex);
  }

  @override
  void dispose() {
    nestedScrollViewKey.currentState?.innerController.removeListener(_listen);
    _tabController.dispose();

    super.dispose();
  }

  void _listen() {
    var nestedScrollViewState = nestedScrollViewKey.currentState;
    if (nestedScrollViewState == null) {
      return;
    }

    if (!nestedScrollViewState.innerController.hasClients) {
      return;
    }

    // Show the "scroll to top" button if we scroll down a bit, and hide it if we go back above
    if (nestedScrollViewState.innerController.positions.any((element) => element.pixels >= 400)) {
      if (!_showBackToTopButton) {
        setState(() {
          _showBackToTopButton = true;
        });
      }
    } else {
      if (_showBackToTopButton) {
        setState(() {
          _showBackToTopButton = false;
        });
      }
    }
  }

  void _onHeaderResized(Size size) {
    setState(() {
      headerHeight = size.height;
      headerResized = true;
    });
  }

  void _scrollToTop() {
    // We scroll the outer controller (the whole nested scroll view and children) to the top
    // TODO: No animation due to Flutter crashing on huge lists (https://github.com/flutter/flutter/issues/52207) (#607)
    nestedScrollViewKey.currentState?.outerController.jumpTo(0);
  }

  /// X sends no post of a protected account to someone who does not follow it.
  Widget _postsOrProtected(Widget posts) => widget.profile.postsHidden
      ? SingleChildScrollView(
          child: StatusCard(
              icon: Icons.lock_outline,
              title: L10n.current.protected_posts_title,
              details: L10n.current.protected_posts_message(widget.profile.user.screenName ?? ''),
              actions: const [],
              level: StatusLevel.info))
      : _unlessSensitive(posts);

  Widget _unlessSensitive(Widget posts) => Consumer<TweetContextState>(
    child: posts,
    builder: (context, model, child) => model.hideSensitive && (widget.profile.user.possiblySensitive ?? false)
        ? SingleChildScrollView(child: SensitiveNotice(details: L10n.of(context).possibly_sensitive_profile))
        : child!,
  );

  Widget _content(ProfileTabs tab) => switch (tab) {
    ProfileTabs.posts => _posts(includeReplies: false),
    ProfileTabs.postsAndReplies => _posts(includeReplies: true),
    ProfileTabs.photos => _media(MediaKind.photos),
    ProfileTabs.media => _media(MediaKind.videos),
    ProfileTabs.saved => _unlessSensitive(ProfileSaved(user: widget.profile.user)),
    // Lists hold no post, so there is nothing to hide
    ProfileTabs.lists => KeptAlive(child: ProfileLists(user: widget.profile.user)),
  };

  Widget _posts({required bool includeReplies}) => _postsOrProtected(ProfileTweets(
      user: widget.profile.user,
      type: 'profile',
      includeReplies: includeReplies,
      pinnedTweets: widget.profile.pinnedTweets));

  Widget _media(MediaKind kind) => _postsOrProtected(ProfileMediaGrid(user: widget.profile.user, kind: kind));

  @override
  Widget build(BuildContext context) {
    // TODO: This shouldn't happen before the profile is loaded
    var user = widget.profile.user;
    if (user.idStr == null) {
      return Container();
    }

    // Make the app bar height the correct aspect ratio based on the header image size (1500x500)
    var deviceSize = MediaQuery.sizeOf(context);
    var bannerHeight = deviceSize.width * (500 / 1500);

    // The flexible space starts behind the status bar, so these offsets must not depend on its height
    var profileImageTop = bannerHeight - 44;
    var profileActionsTop = bannerHeight + 8;
    var profileStuffTop = bannerHeight + 48;

    var theme = Theme.of(context);

    var banner = user.profileBannerUrl;
    var bannerImage = banner == null
        ? Container(height: bannerHeight, color: theme.colorScheme.surfaceContainerHigh)
        : Semantics(
            button: true,
            label: L10n.of(context).profile_banner,
            child: GestureDetector(
              child: ExtendedImage.network(banner, fit: BoxFit.cover, width: deviceSize.width, height: bannerHeight),
              onTap: () {
                Navigator.push(
                  context,
                  MediaViewRoute(
                    builder: (context) =>
                        TweetMediaView(
                            initialIndex: 0,
                            media: [createMediaFromUrl(user.profileBannerUrl)],
                            username: user.screenName ?? "Unknown",
                            tweetMedia: false),
                  ),
                );
              },
            ),
          );

    // The expanded app bar must hold the header and the tab bar; SliverAppBar adds the status bar height itself
    var appBarHeight = profileStuffTop + 16 + headerHeight + kToolbarHeight - MediaQuery.paddingOf(context).top;


    List<RichTextPart> descParts = [];
    if (user.description != null && user.description!.isNotEmpty) {
      descParts = buildRichText(context, user.description!, user.entities?.description,
          showFullLinks: fullLinksEnabled(context));
    }

    return Scaffold(
      body: Stack(children: [
        ExtendedNestedScrollView(
          key: nestedScrollViewKey,
          onlyOneScrollInBody: true,
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              SliverAppBar(
                  expandedHeight: appBarHeight,
                  floating: true,
                  pinned: true,
                  snap: false,
                  forceElevated: innerBoxIsScrolled,
                  automaticallyImplyLeading: false,
                  bottom: AppBar(
                      automaticallyImplyLeading: false,
                      backgroundColor: theme.colorScheme.surface,
                      flexibleSpace: FullWidthTabBar(
                        controller: _tabController,
                        names: [for (final tab in profileTabs) tab.titleBuilder(context)],
                      )),
                  flexibleSpace: FlexibleSpaceBar(
                    centerTitle: true,
                    background: SafeArea(
                      top: false,
                      child: Stack(children: <Widget>[
                        Container(alignment: Alignment.topCenter, child: bannerImage),
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Flexible(
                                child: Container(
                                  margin: EdgeInsets.fromLTRB(16, profileStuffTop, 16, 0),
                                  child: MeasureSize(onChange: _onHeaderResized, child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(user.name!,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
                                          ),
                                          if (user.verified ?? false) const SizedBox(width: 6),
                                          if (user.verified ?? false)
                                            Icon(Icons.verified, size: 24, color: theme.colorScheme.primary),
                                          if (user.protected ?? false) const SizedBox(width: 6),
                                          if (user.protected ?? false)
                                            Icon(Icons.lock, size: 24, color: theme.colorScheme.primary)
                                        ],
                                      ),
                                      Container(
                                        margin: const EdgeInsets.only(bottom: 8),
                                        child: Text('@${(user.screenName!)}',
                                            style: TextStyle(
                                                fontSize: 14,
                                                color: theme.colorScheme.onSurfaceVariant)),
                                      ),
                                      if (user.description != null && user.description!.isNotEmpty)
                                        Container(
                                              margin: const EdgeInsets.only(bottom: 8),
                                              child: SelectableText.rich(
                                                  minLines: 1,
                                                  maxLines: 5,
                                                  TextSpan(
                                                      style: TextStyle(
                                                          height: 1.4,
                                                          color: theme.colorScheme.onSurface),
                                                      children: displayRichText(descParts, linkStyle(context))
                                                  ))),
                                      ProfileMetadata(user),
                                    ],
                                  )),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          alignment: Alignment.topRight,
                          margin: EdgeInsets.fromLTRB(128, profileActionsTop, 16, 16),
                          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                            DiscButton(
                              icon: Icons.search,
                              label: L10n.of(context).search,
                              onPressed: () => Navigator.pushNamed(context, routeSearch,
                                  arguments: SearchArguments(SearchTab.latest,
                                      focusInputOnOpen: true, query: 'from:@${(user.screenName!)} ')),
                            ),
                            ShareLinkButton(path: '/${user.screenName}'),
                            const SizedBox(width: 6),
                            Flexible(child: FollowButton(subscription: UserSubscription.fromUser(user))),
                          ]),
                        ),
                        Container(
                          alignment: Alignment.topLeft,
                          margin: EdgeInsets.fromLTRB(16, profileImageTop, 16, 16),
                          child: CircleAvatar(
                            radius: 50,
                            backgroundColor: theme.colorScheme.surface,
                            child: Semantics(
                              button: true,
                              label: L10n.of(context).profile_picture,
                              child: GestureDetector(
                                child: UserAvatar(uri: user.profileImageUrlHttps, size: 96),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MediaViewRoute(
                                      builder: (context) =>
                                          TweetMediaView(
                                              initialIndex: 0,
                                              media: [createMediaFromUrl(user.profileImageUrlHttps?.replaceAll("_normal", "_400x400"))],
                                              username: user.screenName ?? "Unknown",
                                              tweetMedia: false),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        )
                      ]),
                    ),
                  ))
            ];
          },
          body: TweetContextScope(
            child: TabBarView(
              controller: _tabController,
              children: [for (final tab in profileTabs) _content(tab.id)],
            ),
          ),
        ),

        // If we haven't resized the description widget yet, display an overlay container so we don't see the resize
        // TODO: This flickers
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          child: headerResized
              ? Container(key: const Key('loaded'))
              : Container(
                  key: const Key('waiting'),
                  height: double.infinity,
                  color: theme.colorScheme.surface,
                ),
        )
      ]),
      floatingActionButton: _showBackToTopButton == false
          ? null
          : FloatingActionButton(
              onPressed: _scrollToTop,
              child: Icon(Icons.arrow_upward, semanticLabel: L10n.of(context).scroll_to_top),
            ),
    );
  }
}
