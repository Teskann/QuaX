import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_triple/flutter_triple.dart';

import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/home_app_bar.dart';
import 'package:quax/ui/list_sheet.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/saved/folder_picker.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_filters.dart';
import 'package:quax/saved/saved_filters_screen.dart';
import 'package:quax/saved/saved_search_model.dart';
import 'package:quax/saved/saved_order.dart';
import 'package:quax/saved/saved_tab_order.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/saved/stored_post.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/back_interceptors.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/filters_button.dart';
import 'package:quax/ui/active_filter_chips.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/ui/pills.dart';
import 'package:quax/ui/system_bar_fade.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/ui/skeleton_builder.dart';
import 'package:quax/ui/search_field.dart';

/// The id of the saved page among the pages of the home screen.
const savedPageId = 'saved';

class SavedScreen extends StatefulWidget {
  final ScrollController scrollController;

  const SavedScreen({super.key, required this.scrollController});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> with AutomaticKeepAliveClientMixin<SavedScreen> {
  /// The tab the user tapped, null until then
  String? _pickedTab;
  late final Future<void> _firstFoldersLoad;
  final _searchModel = SavedSearchModel();
  final _searchController = TextEditingController();
  late final BackInterceptors _backInterceptors = context.read<BackInterceptors>();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();

    context.read<SavedTweetModel>().listSavedTweets();
    _firstFoldersLoad = context.read<SavedTweetFolderModel>().listFolders();
    context.read<LikedTweetModel>().listLikedTweets();
    _backInterceptors.add(savedPageId, _onBack);
  }

  @override
  void dispose() {
    _backInterceptors.remove(savedPageId, _onBack);
    _searchController.dispose();
    _searchModel.destroy();
    super.dispose();
  }

  bool _onBack() {
    if (!_searchModel.state.isOpen) return false;
    _closeSearch();
    return true;
  }

  void _closeSearch() {
    _searchController.clear();
    _changeSearch(_searchModel.close);
  }

  /// Runs [change], then goes back to the top if it gives other results.
  void _changeSearch(VoidCallback change) {
    final before = _searchModel.state.criteria;
    change();
    if (_searchModel.state.criteria != before) widget.scrollController.jumpTo(0);
  }

  String _shownTab(List<String> visibleTabs) {
    final picked = _pickedTab;
    if (picked != null && visibleTabs.contains(picked)) return picked;
    // Every tab may be hidden
    return visibleTabs.firstOrNull ?? savedTabAll;
  }

  Future<void> _refresh(String tab) async {
    // Silent reload: keeps the current list on screen while the RefreshIndicator
    // spinner runs, and swaps in the fresh data only once it is ready.
    if (tab == savedTabFavorites) {
      await context.read<LikedTweetModel>().refreshLikedTweets();
    } else {
      await context.read<SavedTweetModel>().refreshSavedTweets();
    }
  }

  Future<void> _openFilters() async {
    final prefs = PrefService.of(context, listen: false);
    final draft = (filters: _searchModel.state.filters, order: SavedOrder.parse(prefs.get(optionSavedOrder)));
    final edited = await SavedFiltersScreen.open(context, draft);
    if (edited == null || !mounted) return;
    _changeSearch(() => _searchModel.filter(edited.filters));
    if (edited.order == draft.order) return;
    widget.scrollController.jumpTo(0);
    await prefs.set(optionSavedOrder, edited.order.prefValue);
  }

  Widget _buildEmptyState(String tab, {required bool filtering}) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Text(switch (tab) {
              _ when filtering => L10n.of(context).no_results,
              savedTabAll => L10n.of(context).you_have_not_saved_any_tweets_yet,
              savedTabFavorites => L10n.of(context).no_liked_posts_yet,
              _ => L10n.of(context).folder_is_empty,
            }),
          ),
        ),
      ),
    );
  }

  List<SavedTweet> _postsInTab(String tab, List<SavedTweet> tweets, List<SavedTweetFolder> folders) {
    switch (tab) {
      case savedTabAll:
        return tweets;
      case savedTabUnfiled:
        // A backup may restore posts without their folders, and no other tab would show them
        final existingIds = folders.map((folder) => folder.id).toSet();
        return tweets.where((e) => e.folderIds.intersection(existingIds).isEmpty).toList();
      default:
        return tweets.where((e) => e.folderIds.contains(tab)).toList();
    }
  }

  Widget _buildTabStrip(List<SavedTweetFolder> folders, List<String> visibleTabs, String shownTab) {
    final onlyAll = visibleTabs.every((tab) => tab == savedTabAll);
    if (onlyAll) {
      return const SizedBox.shrink();
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          for (final tab in visibleTabs)
            _tabChip(tab: tab, label: _tabLabel(tab, folders), selected: tab == shownTab),
        ],
      ),
    );
  }

  String _tabLabel(String tab, List<SavedTweetFolder> folders) => switch (tab) {
    savedTabAll => L10n.of(context).all,
    savedTabUnfiled => L10n.of(context).unfiled,
    savedTabFavorites => L10n.of(context).favorites,
    _ => folders.firstWhere((folder) => folder.id == tab).name,
  };

  Widget _tabChip({required String tab, required String label, required bool selected}) {
    var isFolder = tab != savedTabAll && tab != savedTabUnfiled;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: GestureDetector(
        onLongPress: isFolder ? () => _showFolderMenu(tab, label) : null,
        child: Theme(
          data: Theme.of(context).copyWith(
            splashFactory: NoSplash.splashFactory,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: ChoiceChip(
            label: Text(label),
            selected: selected,
            onSelected: (_) => _openTab(tab),
          ),
        ),
      ),
    );
  }

  void _openTab(String tab) {
    // The header may float over the posts, and would hide the first one of a shorter tab
    widget.scrollController.jumpTo(0);
    FocusScope.of(context).unfocus();
    setState(() => _pickedTab = tab);
  }

  Future<void> _manageFolders() async {
    await Navigator.pushNamed(context, routeSavedFolders);
    if (mounted) setState(() {});
  }

  Future<void> _showFolderMenu(String folderId, String label) async {
    var folderModel = context.read<SavedTweetFolderModel>();
    var matches = folderModel.state.where((f) => f.id == folderId);
    if (matches.isEmpty) {
      return;
    }
    var folder = matches.first;

    await HapticFeedback.lightImpact();
    if (!mounted) {
      return;
    }

    await showListSheet(
      context,
      (sheetContext) => ListSheet(
        title: label,
        footer: ListTile(
          leading: const Icon(Icons.folder_copy_outlined),
          title: Text(L10n.of(sheetContext).manage_folders),
          onTap: () {
            Navigator.pop(sheetContext);
            _manageFolders();
          },
        ),
        children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(L10n.of(sheetContext).rename),
            onTap: () {
              Navigator.pop(sheetContext);
              showCreateFolderDialog(context, folderModel, existing: folder);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: Text(L10n.of(sheetContext).delete),
            onTap: () {
              Navigator.pop(sheetContext);
              showDeleteFolderDialog(context, folderModel, folder);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSavedPosts(String tab, List<SavedTweetFolder> folders) {
    final model = context.read<SavedTweetModel>();
    return _buildPosts<SavedTweetModel, SavedTweet>(
      model,
      tab: tab,
      onRetry: model.listSavedTweets,
      postsOfTab: (tweets) => _postsInTab(tab, tweets, folders),
    );
  }

  Widget _buildLikedPosts() {
    final model = context.read<LikedTweetModel>();
    return _buildPosts<LikedTweetModel, LikedTweet>(
      model,
      tab: savedTabFavorites,
      onRetry: model.listLikedTweets,
      postsOfTab: (tweets) => tweets,
    );
  }

  Widget _loadError(Object error, {required VoidCallback onRetry}) => FullPageErrorWidget(
    error: error,
    stackTrace: null,
    prefix: (l10n) => l10n.unable_to_load_the_tweets,
    onRetry: onRetry,
  );

  Widget _buildPosts<S extends Store<List<T>>, T extends StoredPost>(
    S store, {
    required String tab,
    required VoidCallback onRetry,
    required List<T> Function(List<T> posts) postsOfTab,
  }) => SkeletonBuilder<S, List<T>>(
    store: store,
    onError: (_, error) => _loadError(error, onRetry: onRetry),
    onLoading: (_) => const TweetsSkeletonPage(),
    onState: (context, posts) => ScopedBuilder<SavedSearchModel, SavedSearch>(
      store: _searchModel,
      onState: (context, search) => _buildPostList(postsOfTab(posts), tab: tab, search: search),
    ),
  );

  Widget _buildPostList<T extends StoredPost>(List<T> posts, {required String tab, required SavedSearch search}) {
    final order = SavedOrder.parse(PrefService.of(context).get(optionSavedOrder));
    final shown = order.apply(search.apply(posts));
    return RefreshIndicator(
      onRefresh: () => _refresh(tab),
      child: shown.isEmpty
          ? _buildEmptyState(tab, filtering: search.isFiltering)
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(top: 4, bottom: MediaQuery.paddingOf(context).bottom),
              itemCount: shown.length,
              separatorBuilder: (_, _) => const TweetSeparator(),
              itemBuilder: (_, index) => SavedTweetTile(id: shown[index].id, content: shown[index].content),
            ),
    );
  }

  Widget _searchAppBar(SavedSearch search) => AppBar(
    automaticallyImplyLeading: false,
    titleSpacing: 12,
    title: SearchField(
      controller: _searchController,
      hint: L10n.of(context).search_your_saved_posts,
      autofocus: true,
      onChanged: (query) => _changeSearch(() => _searchModel.search(query)),
      onBack: _closeSearch,
      trailing: FiltersButton(count: search.filters.active.length, onPressed: _openFilters),
    ),
    actions: const [SettingsButton()],
  );

  Widget _titleAppBar() {
    final l10n = L10n.of(context);
    return AppBar(
      automaticallyImplyLeading: false,
      title: HomePageTitle(l10n.saved),
      actions: [
        DiscButton(icon: Icons.search, label: l10n.search_your_saved_posts, onPressed: _searchModel.open),
        DiscButton(icon: Icons.folder_copy_outlined, label: l10n.manage_folders, onPressed: _manageFolders),
        const SettingsButton(),
      ],
    );
  }

  Widget _filterChips(SavedFilters filters) => ActiveFilterChips(
    labels: {for (final filter in filters.active) filter: savedFilterLabel(L10n.of(context), filter)},
    onRemoved: (filter) => _changeSearch(() => _searchModel.filter(filters.without(filter))),
    onTap: _openFilters,
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final folderModel = context.read<SavedTweetFolderModel>();
    // The folders tell which tab to open on. Only their first load shows the skeleton: they are listed again
    // elsewhere, which must not hide the posts.
    return FutureBuilder(
      future: _firstFoldersLoad,
      builder: (_, load) => ScopedBuilder<SavedTweetFolderModel, List<SavedTweetFolder>>(
        store: folderModel,
        onState: (_, folders) => _page(
          folders,
          foldersLoading: load.connectionState != ConnectionState.done,
          foldersError: folderModel.triple.error,
        ),
      ),
    );
  }

  Widget _page(List<SavedTweetFolder> folders, {required bool foldersLoading, required Object? foldersError}) {
    final visibleTabs = visibleSavedTabs(folders, PrefService.of(context, listen: false));
    final shownTab = _shownTab(visibleTabs);
    final foldersReady = !foldersLoading && foldersError == null;

    return StatusBarCover(
      child: NestedScrollView(
        controller: widget.scrollController,
        floatHeaderSlivers: true,
        headerSliverBuilder: (_, _) => [
          _header(tabStrip: foldersReady ? _buildTabStrip(folders, visibleTabs, shownTab) : null),
        ],
        body: TweetContextScope(
          child: FadeFromSkeleton(
            loading: foldersLoading,
            // Otherwise the search bar keeps the focus, and the keyboard comes back after a post is opened
            child: foldersLoading
                ? const TweetsSkeletonPage()
                : Listener(
                    onPointerDown: (_) => FocusScope.of(context).unfocus(),
                    child: _postsOrError(shownTab, folders, foldersError),
                  ),
          ),
        ),
      ),
    );
  }

  // Unlike the SliverAppBar of the feeds, it needs no fixed height: that of the tabs follows the text size
  Widget _header({required Widget? tabStrip}) => SliverFloatingHeader(
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      child: ScopedBuilder<SavedSearchModel, SavedSearch>(
        store: _searchModel,
        onState: (_, search) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            search.isOpen ? _KeepsScrollPosition(child: _searchAppBar(search)) : _titleAppBar(),
            ?tabStrip,
            if (search.filters != SavedFilters.none) _filterChips(search.filters),
          ],
        ),
      ),
    ),
  );

  Widget _postsOrError(String shownTab, List<SavedTweetFolder> folders, Object? foldersError) {
    if (foldersError != null) {
      return _loadError(foldersError, onRetry: context.read<SavedTweetFolderModel>().listFolders);
    }
    return shownTab == savedTabFavorites ? _buildLikedPosts() : _buildSavedPosts(shownTab, folders);
  }
}

/// Stops the text field of [child] from scrolling the page back to the top to show its cursor.
class _KeepsScrollPosition extends SingleChildRenderObjectWidget {
  const _KeepsScrollPosition({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKeepsScrollPosition();
}

class _RenderKeepsScrollPosition extends RenderProxyBox {
  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {}
}

class SavedTweetTile extends StatelessWidget {
  final String id;
  final String? content;

  const SavedTweetTile({super.key, required this.id, this.content});

  @override
  Widget build(BuildContext context) {
    var content = this.content;
    if (content == null) {
      // The tweet is probably too big to fit inside the cursor and has been removed from the result set
      return SavedTweetTooLarge(id: id);
    }

    var tweet = TweetWithCard.fromJson(jsonDecode(content));

    return TweetTile(key: Key(tweet.idStr!), tweet: tweet);
  }
}

class SavedTweetTooLarge extends StatelessWidget {
  final String id;

  const SavedTweetTooLarge({super.key, required this.id});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading:
                  Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
              title: Text(L10n.current.oops_something_went_wrong),
              subtitle: Text(L10n.current.saved_tweet_too_large),
            ),
          ],
        ),
      ),
    );
  }
}
