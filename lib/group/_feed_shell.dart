import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/ui/home_app_bar.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/_settings.dart';
import 'package:quax/group/feed_refresh_controller.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:quax/ui/pills.dart';
import 'package:quax/ui/system_bar_fade.dart';

class GroupFeedShell extends StatefulWidget {
  final FeedScrollController scrollController;
  final String groupId;
  final WidgetBuilder titleBuilder;
  final WidgetBuilder bodyBuilder;
  final List<Widget> Function(BuildContext) actionsBuilder;

  const GroupFeedShell({
    super.key,
    required this.scrollController,
    required this.groupId,
    required this.titleBuilder,
    required this.bodyBuilder,
    required this.actionsBuilder,
  });

  @override
  State<GroupFeedShell> createState() => _GroupFeedShellState();
}

class _GroupFeedShellState extends State<GroupFeedShell> with AutomaticKeepAliveClientMixin<GroupFeedShell> {
  late final GroupModel _groupModel;
  final FeedRefreshController _feedRefreshController = FeedRefreshController();
  final ShownFeedHolder _shownFeed = ShownFeedHolder();
  // Cached refs captured in didChangeDependencies — accessing the InheritedWidget
  // tree via context.read in dispose() triggers a framework warning, since
  // ancestors may already be unmounted by then.
  SubscriptionsModel? _subscriptionsModel;
  GroupsModel? _groupsModel;

  late final String _callbackKey = 'GroupFeedShell-${widget.groupId}-${identityHashCode(this)}';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _groupModel = GroupModel(widget.groupId)..loadGroup();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final newSubs = context.read<SubscriptionsModel>();
    final newGroups = context.read<GroupsModel>();
    if (!identical(newSubs, _subscriptionsModel) || !identical(newGroups, _groupsModel)) {
      _subscriptionsModel?.removeReloadListener(_callbackKey);
      _groupsModel?.removeReloadListener(_callbackKey);
      _subscriptionsModel = newSubs;
      _groupsModel = newGroups;
      _subscriptionsModel!.addReloadListener(_callbackKey, _onReload);
      _groupsModel!.addReloadListener(_callbackKey, _onReload);
    }
  }

  // Triggered when subscriptions or group memberships change: the feed follows its new chunks without losing its list
  void _onReload() {
    if (!mounted) return;
    _groupModel.loadGroup();
  }

  @override
  void dispose() {
    _subscriptionsModel?.removeReloadListener(_callbackKey);
    _groupsModel?.removeReloadListener(_callbackKey);
    _shownFeed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Provider<GroupModel>.value(
      value: _groupModel,
      builder: (context, child) {
        return MultiProvider(
          providers: [
            Provider<FeedRefreshController>.value(value: _feedRefreshController),
            Provider<ShownFeedHolder>.value(value: _shownFeed),
            InheritedProvider<FeedScrollController>.value(value: widget.scrollController),
          ],
          child: StatusBarCover(
            child: NestedScrollView(
              controller: widget.scrollController,
              floatHeaderSlivers: true,
              headerSliverBuilder: (context, innerBoxIsScrolled) {
                final hasBackButton = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
                return [
                  SliverAppBar(
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    pinned: false,
                    snap: true,
                    floating: true,
                    titleSpacing: hasBackButton ? 4 : 12,
                    title: widget.titleBuilder(context),
                    actions: widget.actionsBuilder(context),
                  ),
                ];
              },
              body: widget.bodyBuilder(context),
            ),
          ),
        );
      },
    );
  }
}

/// The buttons at the end of the bar of a feed.
List<Widget> defaultGroupActions(
  BuildContext context, {
  required GroupModel model,
  FeedScrollController? scrollToTopController,
  bool showMore = true,
}) {
  return [
    if (showMore)
      DiscButton(
        icon: Icons.more_horiz,
        label: L10n.of(context).more_options,
        onPressed: () => showFeedSettings(context, model),
      ),
    if (scrollToTopController != null)
      DiscButton(
        icon: Icons.arrow_upward,
        label: L10n.of(context).scroll_to_top,
        onPressed: () {
          final disableAnimations = PrefService.of(context, listen: false).get(optionDisableAnimations) == true;
          scrollToTopController.scrollToTop(animate: !disableAnimations);
        },
      ),
    DiscButton(
      icon: Icons.refresh,
      label: L10n.of(context).refresh,
      onPressed: () => context.read<FeedRefreshController>().refresh(),
    ),
    const SettingsButton(),
  ];
}
