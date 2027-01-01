import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/back_interceptors.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/group_screen.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/home/_feed.dart';
import 'package:quax/home/_missing.dart';
import 'package:quax/home/_saved.dart';
import 'package:quax/home/home_model.dart';
import 'package:quax/subscriptions/subscriptions.dart';
import 'package:quax/trends/trends_screen.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton_builder.dart';

typedef NavigationTitleBuilder = String Function(BuildContext context);

class NavigationPage {
  final String id;
  final NavigationTitleBuilder titleBuilder;
  final Widget icon;
  final Widget selectedIcon;

  NavigationPage(this.id, this.titleBuilder, this.icon, this.selectedIcon);
}

final List<NavigationPage> defaultHomePages = [
  NavigationPage('feed', (c) => L10n.of(c).home, const Icon(Icons.home_outlined), const Icon(Icons.home)),
  NavigationPage(subscriptionsPageId, (c) => L10n.of(c).subscriptions, const Icon(Icons.people_outlined),
      const Icon(Icons.people)),
  NavigationPage('trending', (c) => L10n.of(c).search, const Icon(Icons.search_outlined), const Icon(Icons.search)),
  NavigationPage(
      savedPageId, (c) => L10n.of(c).saved, const Icon(Icons.bookmark_border_outlined), const Icon(Icons.bookmark)),
];

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    var prefs = PrefService.of(context);
    var model = context.read<HomeModel>();

    return _HomeScreen(prefs: prefs, model: model);
  }
}

class _HomeScreen extends StatefulWidget {
  final BasePrefService prefs;
  final HomeModel model;

  const _HomeScreen({required this.prefs, required this.model});

  @override
  State<_HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<_HomeScreen> {
  int _initialPage = 0;
  List<NavigationPage> _pages = [];

  @override
  void initState() {
    super.initState();

    _buildPages(widget.model.state);
    widget.model.observer(onState: _buildPages);
  }

  void _buildPages(List<HomePage> state) {
    var pages = state.where((element) => element.selected).map((e) => e.page).toList();

    if (widget.prefs.getKeys().contains(optionHomeInitialTab)) {
      _initialPage = max(0, pages.indexWhere((element) => element.id == widget.prefs.get(optionHomeInitialTab)));
    }

    setState(() {
      _pages = pages;
    });
  }

  final trendsFocusNode = FocusNode();

  @override
  Widget build(BuildContext context) {
    return SkeletonBuilder<HomeModel, List<HomePage>>(
      store: widget.model,
      onError: (_, e) => ScaffoldErrorWidget(
        prefix: (l10n) => l10n.unable_to_load_home_pages,
        error: e,
        stackTrace: null,
        onRetry: () async => await widget.model.resetPages(),
        retryText: L10n.current.reset_home_pages,
      ),
      onLoading: (_) => const SafeArea(child: TweetsSkeletonPage()),
      onState: (_, state) {
        return ScaffoldWithBottomNavigation(
          pages: _pages,
          prefs: widget.prefs,
          initialPage: _initialPage,
          builder: (scrollControllers, focusNodes) {
            return List.generate(_pages.length, (index) {
              final page = _pages[index];
              if (page.id.startsWith('group-')) {
                return SubscriptionGroupScreen(
                  scrollController: scrollControllers[index]!,
                  id: page.id.replaceAll('group-', ''),
                  name: page.titleBuilder(context),
                );
              }
              switch (page.id) {
                case 'feed':
                  return FeedScreen(scrollController: scrollControllers[index]!);
                case subscriptionsPageId:
                  return SubscriptionsScreen(
                    scrollController: scrollControllers[index]!,
                  );
                case 'trending':
                  return TrendsScreen(
                    scrollController: scrollControllers[index]!,
                    focusNode: focusNodes[index]!,
                  );
                case savedPageId:
                  return SavedScreen(
                    scrollController: scrollControllers[index]!,
                  );
                default:
                  return const MissingScreen();
              }
            });
          },
        );
      },
    );
  }
}

class ScaffoldWithBottomNavigation extends StatefulWidget {
  final List<NavigationPage> pages;
  final BasePrefService prefs;
  final int initialPage;
  final List<Widget> Function(Map<int, FeedScrollController> scrollControllers, Map<int, FocusNode> focusNodes) builder; // changed here

  const ScaffoldWithBottomNavigation(
      {super.key, required this.pages, required this.prefs, required this.initialPage, required this.builder});

  @override
  State<ScaffoldWithBottomNavigation> createState() => _ScaffoldWithBottomNavigationState();
}

class _ScaffoldWithBottomNavigationState extends State<ScaffoldWithBottomNavigation> {
  late PageController _pageController;
  late int _currentPage;
  final Map<int, FeedScrollController> _scrollControllers = {};
  final Map<int, FocusNode> _focusNodes = {};

  @override
  void initState() {
    super.initState();
    _showPage(widget.initialPage);
    _pageController = PageController(initialPage: widget.initialPage);
    _fitControllersToPages();
  }

  void _showPage(int index) {
    _currentPage = index;
    _publishShownPage(widget.pages[index].id);
  }

  void _publishShownPage(String id) {
    context.read<BackInterceptors>().shownPage = id;
    context.read<ShownFeedId?>()?.showHomePage(id);
  }

  void _leaveForPage(int index) {
    // The page left stays alive, and its search bar would keep the keyboard open
    if (index != _currentPage) FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _showPage(index));
  }

  void _fitControllersToPages() {
    _fitToPageCount(_scrollControllers, FeedScrollController.new);
    _fitToPageCount(_focusNodes, FocusNode.new);
  }

  void _fitToPageCount<T extends ChangeNotifier>(Map<int, T> byPage, T Function() create) {
    final count = widget.pages.length;
    byPage.keys.where((k) => k >= count).toList().forEach((k) => byPage.remove(k)!.dispose());
    for (int i = 0; i < count; i++) {
      byPage.putIfAbsent(i, create);
    }
  }

  @override
  void didUpdateWidget(covariant ScaffoldWithBottomNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pages.length != oldWidget.pages.length) {
      _fitControllersToPages();
    }
    final page = widget.pages.elementAtOrNull(_currentPage);
    if (page != null) _publishShownPage(page.id);
  }

  @override
  Widget build(BuildContext context) {
    final showLabels = widget.prefs.get<bool>(optionShowNavigationLabels) ?? false;
    final iconScale = showLabels ? 1.0 : 1.2;

    return Scaffold(
      body: PageView(
        controller: _pageController,
        onPageChanged: _leaveForPage,
        children: widget.builder(_scrollControllers, _focusNodes),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentPage,
        labelBehavior: showLabels
            ? NavigationDestinationLabelBehavior.alwaysShow
            : NavigationDestinationLabelBehavior.alwaysHide,
        shadowColor: Colors.transparent,
        backgroundColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        height: 60,
        destinations: [
          for (final page in widget.pages)
            NavigationDestination(
              icon: Transform.scale(scale: iconScale, child: page.icon),
              selectedIcon: Transform.scale(scale: iconScale, child: page.selectedIcon),
              label: page.titleBuilder(context),
            ),
        ],
        onDestinationSelected: (index) async {
          if (index == _currentPage) {
            final tappedId = widget.pages[index].id;
            if (tappedId == "feed" || tappedId.startsWith("group-")) {
              final scrollController = _scrollControllers[_currentPage];
              final disableAnimations = widget.prefs.get<bool>(optionDisableAnimations) ?? false;
              if (scrollController != null) {
                await scrollController.scrollToTop(animate: !disableAnimations);
              }
            }
            if (tappedId == "trending") {
              _focusNodes[_currentPage]!.requestFocus();
            }
          }
          _pageController.jumpToPage(index);
          // A PageView that just got more pages reports a wrong page after the jump
          _leaveForPage(index);
        },
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (final controller in [..._scrollControllers.values, ..._focusNodes.values]) {
      controller.dispose();
    }
    super.dispose();
  }
}
