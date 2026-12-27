import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_tweet_list.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/errors.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';

class SubscriptionGroupFeed extends StatefulWidget {
  final SubscriptionGroupGet group;
  final List<FeedChunk> chunks;

  const SubscriptionGroupFeed({
    super.key,
    required this.group,
    required this.chunks,
  });

  @override
  State<SubscriptionGroupFeed> createState() => _SubscriptionGroupFeedState();
}

class _SubscriptionGroupFeedState extends State<SubscriptionGroupFeed> {
  late final ShownFeedModel _model;
  String? _position;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    final subscriptions = context.read<SubscriptionsModel>();
    _model = context.read<ShownFeedHolder>().open(
      () => ShownFeedModel(
        cache: context.read<FeedCache>(),
        chunks: widget.chunks,
        onAuthors: (authors) => unawaited(subscriptions.refreshSubscriptions(authors)),
      ),
    );
    // The list kept by the page may come from before an edit
    _model.withChunks(widget.chunks);
    _readPosition();
  }

  Future<void> _readPosition() async {
    final keepPosition = PrefService.of(context, listen: false).get<bool>(optionKeepFeedOffset) ?? false;
    final position = keepPosition ? await readFeedPosition(await Repository.readOnly(), widget.group.id) : null;
    if (!mounted) return;
    setState(() {
      _position = position;
      _ready = true;
    });
  }

  Future<void> _storePosition(String chainId) async =>
      storeFeedPosition(await Repository.writable(), widget.group.id, chainId);

  @override
  void didUpdateWidget(SubscriptionGroupFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    _model.withChunks(widget.chunks);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.chunks.isEmpty) {
      return Scaffold(body: EmptyGroupFeed(groupId: widget.group.id));
    }
    if (!_ready) {
      return const Scaffold(body: TweetsSkeletonPage());
    }
    final keepPosition = PrefService.of(context).get<bool>(optionKeepFeedOffset) ?? false;
    return Scaffold(
      body: TweetContextScope(
        child: FeedTweetList(
          model: _model,
          emptyMessage: L10n.of(context).could_not_find_any_tweets_from_the_last_7_days,
          initialTopItem: _position,
          onTopItemChanged: keepPosition ? _storePosition : null,
        ),
      ),
    );
  }
}

/// A feed with nothing to load. Without an account, nothing could load anyway, so the user is invited to add one.
class EmptyGroupFeed extends StatelessWidget {
  final String groupId;
  final Future<List<Account>> Function() accounts;

  const EmptyGroupFeed({super.key, required this.groupId, this.accounts = getAccounts});

  @override
  Widget build(BuildContext context) =>
      StreamBuilder(stream: accountsChanged, builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    return FutureBuilder<List<Account>>(
      future: accounts(),
      builder: (context, snapshot) {
        final accounts = snapshot.data;
        if (accounts == null) {
          return const SizedBox.shrink();
        }
        if (accounts.isEmpty) {
          return SingleChildScrollView(
            child: ErrorCard(
              error: NoAccountAvailableException(),
              stackTrace: null,
              prefix: (l10n) => l10n.unable_to_load_the_tweets_for_the_feed,
            ),
          );
        }
        final l10n = L10n.of(context);
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              groupId == followingFeedId
                  ? l10n.no_subscriptions_try_searching_or_importing_some
                  : l10n.this_group_contains_no_subscriptions,
              textAlign: TextAlign.center,
            ),
          ),
        );
      },
    );
  }
}
