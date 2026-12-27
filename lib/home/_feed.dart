import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/home/_for_you.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/_feed_shell.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/group/group_screen.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/subscriptions/users_model.dart';

typedef FeedTabTitleBuilder = String Function(BuildContext context);

enum FeedTab { following, foryou }

class FeedTabOption {
  final FeedTab id;
  final FeedTabTitleBuilder titleBuilder;

  FeedTabOption(this.id, this.titleBuilder);
}

final List<FeedTabOption> feedTabs = [
  FeedTabOption(FeedTab.following, (c) => L10n.of(c).following),
  FeedTabOption(FeedTab.foryou, (c) => L10n.of(c).foryou),
];

FeedTab feedTabFromId(String? id) =>
    FeedTab.values.firstWhere((e) => e.name == id, orElse: () => FeedTab.following);

class FeedScreen extends StatefulWidget {
  final FeedScrollController scrollController;
  final String id;
  final String name;

  const FeedScreen({super.key, required this.scrollController, required this.id, required this.name});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final TweetFeedController _feedController = TweetFeedController();
  late FeedTab _tab;

  @override
  void initState() {
    super.initState();
    final defaultTab = PrefService.of(context, listen: false).get<String>(optionHomeDefaultFeedTab);
    final followed = context.read<SubscriptionsModel>().state.whereType<UserSubscription>();
    // Following would be empty for someone who follows nobody yet
    _show(followed.isEmpty ? FeedTab.foryou : feedTabFromId(defaultTab));
  }

  void _show(FeedTab tab) {
    _tab = tab;
    context.read<ShownFeedId?>()?.showInMainFeed(following: tab == FeedTab.following);
  }

  @override
  Widget build(BuildContext context) {
    final BasePrefService prefs = PrefService.of(context);
    final tab = _tab;

    return GroupFeedShell(
      scrollController: widget.scrollController,
      groupId: widget.id,
      titleBuilder: (context) => DropdownMenu<FeedTab>(
        initialSelection: tab,
        inputDecorationTheme: const InputDecorationTheme(
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          enabledBorder: InputBorder.none,
        ),
        dropdownMenuEntries:
            feedTabs.map((e) => DropdownMenuEntry(value: e.id, label: e.titleBuilder(context))).toList(),
        onSelected: (value) {
          setState(() => _show(value!));
        },
      ),
      actionsBuilder: (context) {
        final model = context.read<GroupModel>();
        return defaultGroupActions(
          context,
          model: model,
          showMore: tab == FeedTab.following,
        );
      },
      bodyBuilder: (context) {
        if (tab == FeedTab.following) {
          return SubscriptionGroupScreenContent(id: widget.id);
        }
        return ForYouTweets(_feedController, type: 'profile', includeReplies: false, pref: prefs);
      },
    );
  }
}
