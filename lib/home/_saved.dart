import 'dart:convert';

import 'package:material_ui/material_ui.dart';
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
import 'package:quax/saved/saved_tab_order.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/errors.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/ui/pills.dart';
import 'package:quax/ui/system_bar_fade.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:quax/ui/skeleton_builder.dart';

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

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();

    context.read<SavedTweetModel>().listSavedTweets();
    _firstFoldersLoad = context.read<SavedTweetFolderModel>().listFolders();
    context.read<LikedTweetModel>().listLikedTweets();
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

  Widget _buildEmptyState(String tab) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Text(switch (tab) {
              savedTabAll => L10n.of(context).you_have_not_saved_any_tweets_yet,
              savedTabFavorites => L10n.of(context).no_liked_posts_yet,
              _ => L10n.of(context).folder_is_empty,
            }),
          ),
        ),
      ),
    );
  }

  List<SavedTweet> _postsOf(String tab, List<SavedTweet> tweets, List<SavedTweetFolder> folders) {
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

  Widget _savedPosts(String tab, List<SavedTweetFolder> folders) {
    final model = context.read<SavedTweetModel>();
    return _posts<SavedTweetModel, SavedTweet>(
      model,
      tab: tab,
      onRetry: model.listSavedTweets,
      tilesOf: (tweets) => [for (final tweet in _postsOf(tab, tweets, folders)) (id: tweet.id, content: tweet.content)],
    );
  }

  Widget _likedPosts() {
    final model = context.read<LikedTweetModel>();
    return _posts<LikedTweetModel, LikedTweet>(
      model,
      tab: savedTabFavorites,
      onRetry: model.listLikedTweets,
      tilesOf: (tweets) => [for (final tweet in tweets) (id: tweet.id, content: tweet.content)],
    );
  }

  Widget _loadError(Object error, {required VoidCallback onRetry}) => FullPageErrorWidget(
    error: error,
    stackTrace: null,
    prefix: (l10n) => l10n.unable_to_load_the_tweets,
    onRetry: onRetry,
  );

  Widget _posts<S extends Store<List<T>>, T>(
    S store, {
    required String tab,
    required VoidCallback onRetry,
    required List<({String id, String? content})> Function(List<T> posts) tilesOf,
  }) => SkeletonBuilder<S, List<T>>(
    store: store,
    onError: (_, error) => _loadError(error, onRetry: onRetry),
    onLoading: (_) => const TweetsSkeletonPage(),
    onState: (context, posts) {
      final tiles = tilesOf(posts);
      return RefreshIndicator(
        onRefresh: () => _refresh(tab),
        child: tiles.isEmpty
            ? _buildEmptyState(tab)
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(top: 4, bottom: MediaQuery.paddingOf(context).bottom),
                itemCount: tiles.length,
                separatorBuilder: (_, _) => const TweetSeparator(),
                itemBuilder: (_, index) => SavedTweetTile(id: tiles[index].id, content: tiles[index].content),
              ),
      );
    },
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
            child: foldersLoading ? const TweetsSkeletonPage() : _postsOrError(shownTab, folders, foldersError),
          ),
        ),
      ),
    );
  }

  // Unlike the SliverAppBar of the feeds, it needs no fixed height: that of the tabs follows the text size
  Widget _header({required Widget? tabStrip}) => SliverFloatingHeader(
    child: Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppBar(
            automaticallyImplyLeading: false,
            title: HomePageTitle(L10n.current.saved),
            actions: [
              DiscButton(icon: Icons.folder_copy_outlined, label: L10n.current.manage_folders, onPressed: _manageFolders),
              const SettingsButton(),
            ],
          ),
          ?tabStrip,
        ],
      ),
    ),
  );

  Widget _postsOrError(String shownTab, List<SavedTweetFolder> folders, Object? foldersError) {
    if (foldersError != null) {
      return _loadError(foldersError, onRetry: context.read<SavedTweetFolderModel>().listFolders);
    }
    return shownTab == savedTabFavorites ? _likedPosts() : _savedPosts(shownTab, folders);
  }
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
