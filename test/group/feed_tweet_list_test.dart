import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_refresh_controller.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/feed_tweet_list.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:quax/group/unrelated_tweets_warning.dart';
import 'package:quax/release_notes/release_notes.dart';
import 'package:quax/release_notes/release_notes_card.dart';
import 'package:quax/release_notes/release_notes_model.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/errors.dart';

import '../fixtures.dart';
import '../helpers/recording_feed_cache.dart';
import '../helpers/regulated_fetch.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import '../ui/skeleton_picture.dart';
import 'open_feed.dart';

final _posts = Twitter.parseSearchTimeline(
  fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true).body,
).chains;

/// A cache the test fills, that tells its writes as the background refresh would.
class _Cache extends Fake implements FeedCache {
  final told = StreamController<String>.broadcast(sync: true);
  Map<String, List<CachedPage>> pages;
  Set<String> unrelated = {};

  _Cache(this.pages);

  @override
  Stream<String> get stored => told.stream;

  @override
  Future<Map<String, List<CachedPage>>> cachedPagesByChunk(Iterable<String> hashes) async => pages;

  @override
  Future<Set<String>> chunksWithUnrelatedPosts(Iterable<String> hashes) async => unrelated;

  @override
  Future<CachedPage?> cachedPageAfter(String hash, String cursor) async => null;

  @override
  Future<void> storeNextPage(String hash, String cursor, TweetStatus nextPage) async {}
}

/// The refresh of the app, telling the screens [state].
BackgroundRefreshModel _refresh(BackgroundRefreshState state) => BackgroundRefreshModel(
  cache: RecordingFeedCache(),
  fetch: ScriptedX().fetch,
  accounts: () => const [],
  accountsChanged: const Stream.empty(),
  feeds: () async => const {},
  shownFeed: ShownFeedId(),
  refreshInterval: () => null,
  onAuthors: (_) {},
  random: Random(1),
)..update(state);

/// The refresh of the app, whose pulls [pull] answers.
class _PulledRefresh extends BackgroundRefreshModel {
  final Future<bool> Function(Set<String> hashes) pull;

  _PulledRefresh(this.pull)
    : super(
        cache: RecordingFeedCache(),
        fetch: ScriptedX().fetch,
        accounts: () => const [],
        accountsChanged: const Stream.empty(),
        feeds: () async => const {},
        shownFeed: ShownFeedId(),
        refreshInterval: () => null,
        onAuthors: (_) {},
        random: Random(1),
      );

  @override
  Future<bool> refreshFeed(Set<String> hashes) => pull(hashes);
}

Future<ShownFeedModel> _show(
  WidgetTester tester,
  _Cache cache, {
  List<Uri>? sent,
  int status = 200,
  Map<String, dynamic> prefs = const {},
  BackgroundRefreshState? refresh,
  BackgroundRefreshModel? refreshModel,
  ReleaseNotesModel? releaseNotes,
  FeedRefreshController? refreshButton,
  String? initialTopItem,
  FeedScrollController? scroll,
  void Function(String id)? onTopItemChanged,
}) async {
  final scrollController = scroll ?? FeedScrollController();
  final model = ShownFeedModel(
    cache: cache,
    chunks: [flutterDevChunk],
    onAuthors: (_) {},
    send: (uri) async {
      sent?.add(uri);
      return checkStatusCode(xResponse(status));
    },
  );
  await model.open();
  await pumpInApp(
    tester,
    MultiProvider(
      providers: [
        InheritedProvider<FeedScrollController>.value(value: scrollController),
        Provider<BackgroundRefreshModel?>.value(value: refreshModel ?? (refresh == null ? null : _refresh(refresh))),
        Provider<ReleaseNotesModel?>.value(value: releaseNotes),
        Provider<FeedRefreshController?>.value(value: refreshButton),
      ],
      // Under a floating bar, as in GroupFeedShell
      child: NestedScrollView(
        controller: scrollController,
        floatHeaderSlivers: true,
        headerSliverBuilder: (_, _) => [const SliverAppBar(pinned: false, snap: true, floating: true, title: Text('Bar'))],
        body: withAppModels(
          FeedTweetList(
            model: model,
            emptyMessage: 'Nothing here',
            initialTopItem: initialTopItem,
            onTopItemChanged: onTopItemChanged,
          ),
        ),
      ),
    ),
    settle: false,
    prefs: {optionMediaDisableAutoload: true, ...prefs},
  );
  await tester.pump();
  return model;
}

/// Lets the list rebuild, without waiting for the spinners and images that never settle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Map<String, List<CachedPage>> _cached(List<TweetChain> chains, {String? cursor}) => {
  flutterDevChunk.hash: [CachedPage(chains, cursor)],
};

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('F38 Should build the list again on a pull', (tester) async {
    final sent = <Uri>[];
    final cache = _Cache(_cached(_posts.skip(1).toList()));
    await _show(tester, cache, sent: sent);
    cache.pages = _cached(_posts);

    await tester.fling(find.byType(TweetConversation).first, const Offset(0, 400), 1000);
    await _settle(tester);

    expect(
      find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id),
      findsOneWidget,
      reason: 'The newest post the refresh stored shows at the top',
    );
    expect(sent, isEmpty, reason: 'The list itself asks X nothing: the refresh does');
  });

  testWidgets('Should show the posts a pull brought, once X answered', (tester) async {
    final answer = Completer<bool>();
    final asked = <Set<String>>[];
    final cache = _Cache(_cached(_posts.skip(1).toList()));
    await _show(
      tester,
      cache,
      refreshModel: _PulledRefresh((hashes) {
        asked.add(hashes);
        return answer.future;
      }),
    );
    final newest = find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id);

    await tester.fling(find.byType(TweetConversation).first, const Offset(0, 400), 1000);
    await _settle(tester);
    expect(asked, [
      {flutterDevChunk.hash},
    ], reason: 'A pull refreshes the feed once');
    expect(find.byType(RefreshProgressIndicator), findsOneWidget, reason: 'The pull waits for X');

    cache.pages = _cached(_posts);
    answer.complete(true);
    await _settle(tester);

    expect(newest, findsOneWidget, reason: 'The post X just gave shows at the top');
  });

  testWidgets('Should show the error of a pull X did not answer', (tester) async {
    final refresh = _PulledRefresh((_) async => false)
      ..update(
        BackgroundRefreshState(
          toLoad: {flutterDevChunk.hash},
          accountErrors: {
            'alice': (
              error: RateLimitedException(null),
              hash: flutterDevChunk.hash,
              account: 'alice',
              endpoint: searchTimelinePath,
              sent: 1,
            ),
          },
        ),
      );
    await _show(tester, _Cache(_cached(_posts)), refreshModel: refresh);
    double cardBottom() => tester.getBottomLeft(find.byType(ErrorCard, skipOffstage: false)).dy;
    final listTop = tester.getTopLeft(find.byType(CustomScrollView)).dy;
    expect(cardBottom(), lessThanOrEqualTo(listTop), reason: 'The card waits above the list');

    await tester.fling(find.byType(TweetConversation).first, const Offset(0, 400), 1000);
    await _settle(tester);

    expect(cardBottom(), greaterThan(listTop), reason: 'The user learns why the pull brought nothing');
  });

  group('F48: back to the top', () {
    Finder newest() => find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id);
    double topOfList(WidgetTester tester) => tester.getTopLeft(find.byType(CustomScrollView)).dy + 4;

    testWidgets('Should jump to the top of a list opened on the post kept', (tester) async {
      final scroll = FeedScrollController();
      await _show(tester, _Cache(_cached(_posts)), initialTopItem: _posts[5].id, scroll: scroll);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await _settle(tester);

      unawaited(scroll.scrollToTop(animate: true));
      await tester.pump();
      await tester.pump();

      expect(tester.getTopLeft(newest()).dy, topOfList(tester), reason: 'No animation through posts laid out anew');
    });

    testWidgets('Should keep the bar and the posts in place once scrolled back to the top', (tester) async {
      await _show(tester, _Cache(_cached(_posts)), initialTopItem: _posts[1].id);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 1500));
      await _settle(tester);

      expect(tester.getTopLeft(find.text('Bar')).dy, greaterThanOrEqualTo(0), reason: 'The bar stays shown');
      expect(tester.getTopLeft(newest()).dy, topOfList(tester), reason: 'The newest post stays at the top');
    });

    testWidgets('Should animate once the list went back to its top', (tester) async {
      final scroll = FeedScrollController();
      await _show(tester, _Cache(_cached(_posts)), initialTopItem: _posts[1].id, scroll: scroll);
      await tester.fling(find.byType(CustomScrollView), const Offset(0, 3000), 3000);
      await _settle(tester);
      expect(tester.getTopLeft(newest()).dy, topOfList(tester), reason: 'The user scrolled back to the top');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await _settle(tester);

      unawaited(scroll.scrollToTop(animate: true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getTopLeft(newest()).dy, lessThan(topOfList(tester)), reason: 'It animates over the whole way');

      await _settle(tester);
      expect(tester.getTopLeft(newest()).dy, topOfList(tester), reason: 'It ends at the top');
    });
  });

  testWidgets('F43 Should show the loading while a chunk was never loaded', (tester) async {
    await _show(tester, _Cache({}), refresh: BackgroundRefreshState(toLoad: {flutterDevChunk.hash}));

    expect(find.byType(TweetsSkeletonPage), findsOneWidget, reason: 'The refresh will load the feed');
  });

  testWidgets('Should fade from the skeleton to the posts once they load', (tester) async {
    final cache = _Cache({});
    await _show(tester, cache, refresh: BackgroundRefreshState(toLoad: {flutterDevChunk.hash}));

    cache.pages = _cached(_posts);
    cache.told.add(flutterDevChunk.hash);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    final post = find.byType(TweetConversation).first;
    expect(skeletonOverContent(tester), closeTo(0.5, 0.1), reason: 'The skeleton should be halfway out');
    expect(
      find.ancestor(of: post, matching: find.byType(Opacity)),
      findsNothing,
      reason: 'Drawing a whole page through a transparent layer at each frame makes openings lag',
    );

    await tester.pump(const Duration(milliseconds: 200));
    expect(skeletonOverContent(tester), 0, reason: 'The posts should end fully shown');
  });

  testWidgets('Should show no skeleton when posts replace the message of an empty feed', (tester) async {
    final cache = _Cache({});
    await _show(tester, cache, refresh: const BackgroundRefreshState(toLoad: {}));

    cache.pages = _cached(_posts);
    cache.told.add(flutterDevChunk.hash);
    await tester.pump();
    await tester.pump();
    expect(find.byType(TweetConversation), findsWidgets, reason: 'The posts should show');
    expect(find.byType(TweetsSkeletonPage), findsNothing, reason: 'Nothing was loading on the screen');
  });

  testWidgets('F43 Should show the message of an empty feed once X answered its chunks with no post', (tester) async {
    await _show(tester, _Cache({}), refresh: const BackgroundRefreshState(toLoad: {}));

    expect(find.text('Nothing here'), findsOneWidget, reason: 'X answered, with no post, so nothing is cached');
  });

  testWidgets('Should tell to pull a feed never loaded when it does not load by itself', (tester) async {
    await _show(
      tester,
      _Cache({}),
      refresh: BackgroundRefreshState(toLoad: const {}, awaitingPull: {flutterDevChunk.hash}),
    );

    expect(find.text('Pull down to load the posts'), findsOneWidget, reason: 'Nothing else loads the feed');
    expect(find.byType(TweetsSkeletonPage), findsNothing, reason: 'Nothing is loading');
  });

  testWidgets('F43 Should show the error of a feed that failed to load, rather than a loading', (tester) async {
    await _show(
      tester,
      _Cache({}),
      refresh: BackgroundRefreshState(
        toLoad: {flutterDevChunk.hash},
        chunkErrors: {
          flutterDevChunk.hash: (
            error: NotFoundException(),
            hash: flutterDevChunk.hash,
            account: 'alice',
            endpoint: searchTimelinePath,
            sent: 1,
          ),
        },
      ),
    );

    expect(find.byType(TweetsSkeletonPage), findsNothing, reason: 'The load ended');
    expect(find.byType(ErrorCard), findsOneWidget, reason: 'The user learns why the feed stays empty');
  });

  testWidgets('F67 Should hide the release notes once the list is built again', (tester) async {
    final notes = ReleaseNotesModel('4.20.1')
      ..update(const [
        ReleaseNote(version: '4.20.1', notes: ['Latest']),
      ]);
    await _show(tester, _Cache(_cached(_posts)), releaseNotes: notes);
    expect(find.byType(ReleaseNotesCard), findsOneWidget, reason: 'The notes of the new version show above the feed');

    await tester.fling(find.byType(TweetConversation).first, const Offset(0, 400), 1000);
    await _settle(tester);

    expect(find.byType(ReleaseNotesCard), findsNothing, reason: 'A pull hides them, as no request can fail');
  });

  testWidgets('F39 Should build the list again from the refresh button of the bar, without any request', (
    tester,
  ) async {
    final sent = <Uri>[];
    final button = FeedRefreshController();
    final cache = _Cache(_cached(_posts.skip(1).toList()));
    await _show(tester, cache, sent: sent, refreshButton: button);
    cache.pages = _cached(_posts);

    unawaited(button.refresh());
    await _settle(tester);

    expect(
      find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id),
      findsOneWidget,
      reason: 'The button does what a pull does',
    );
    expect(sent, isEmpty, reason: 'It asks X nothing');
  });

  testWidgets('F54 Should show the error of a next page at the bottom, with Retry', (tester) async {
    final model = await _show(tester, _Cache(_cached(_posts, cursor: 'next')), status: 503);

    await model.loadMore();
    await tester.pump();
    await tester.dragUntilVisible(find.text('Retry'), find.byType(CustomScrollView), const Offset(0, -500));

    expect(find.text('Retry'), findsOneWidget, reason: 'The error card at the bottom stays, with its action');
  });

  testWidgets('F68 Should warn about posts of accounts the feed does not follow', (tester) async {
    await _show(tester, _Cache(_cached(_posts))..unrelated = {flutterDevChunk.hash});

    expect(find.byType(UnrelatedTweetsWarning), findsOneWidget, reason: 'The chunk got posts of other accounts');
  });

  testWidgets('F68 Should not warn about them when the user turned the warning off', (tester) async {
    await _show(
      tester,
      _Cache(_cached(_posts))..unrelated = {flutterDevChunk.hash},
      prefs: {optionDisableWarningsForUnrelatedPostsInFeed: true},
    );

    expect(find.byType(UnrelatedTweetsWarning), findsNothing, reason: 'The user turned the warning off');
  });

  testWidgets('F38 Should end on the newest post at the top, when the list opened lower', (tester) async {
    final button = FeedRefreshController();
    await _show(tester, _Cache(_cached(_posts)), refreshButton: button, initialTopItem: _posts[5].id);
    final newest = find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id);
    expect(
      tester.getTopLeft(find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts[5].id)).dy,
      tester.getTopLeft(find.byType(CustomScrollView)).dy,
      reason: 'The list opened on the post kept',
    );

    unawaited(button.refresh());
    await _settle(tester);

    expect(
      tester.getTopLeft(newest).dy,
      tester.getTopLeft(find.byType(CustomScrollView)).dy + 4,
      reason: 'The rebuilt list shows its newest post at the top',
    );
  });

  testWidgets('F37 Should open at the top when the post kept is no longer listed', (tester) async {
    await _show(tester, _Cache(_cached(_posts)), initialTopItem: 'gone');

    expect(
      tester.getTopLeft(find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id)).dy,
      tester.getTopLeft(find.byType(CustomScrollView)).dy + 4,
      reason: 'The post kept left the cache, so the list opens on its newest post',
    );
  });

  testWidgets('F55 Should keep the cards of the refresh above the posts, without moving them', (tester) async {
    await _show(
      tester,
      _Cache(_cached(_posts)),
      refresh: BackgroundRefreshState(
        toLoad: {flutterDevChunk.hash},
        accountErrors: {
          'alice': (
            error: NotFoundException(),
            hash: flutterDevChunk.hash,
            account: 'alice',
            endpoint: searchTimelinePath,
            sent: 1,
          ),
        },
      ),
    );

    expect(
      tester.getTopLeft(find.byWidgetPredicate((w) => w is TweetConversation && w.id == _posts.first.id)).dy,
      tester.getTopLeft(find.byType(CustomScrollView)).dy + 4,
      reason: 'The newest post stays at the top of the screen',
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
    await tester.pump();
    expect(find.byType(ErrorCard), findsOneWidget, reason: 'The card shows when the user scrolls up');
  });

  testWidgets('F43 Should show the card of an account in place of an empty list', (tester) async {
    await _show(
      tester,
      _Cache({}),
      refresh: BackgroundRefreshState(
        toLoad: {flutterDevChunk.hash},
        accountErrors: {
          'alice': (
            error: NotFoundException(),
            hash: flutterDevChunk.hash,
            account: 'alice',
            endpoint: searchTimelinePath,
            sent: 1,
          ),
        },
      ),
    );

    expect(find.byType(ErrorCard), findsOneWidget, reason: 'X refused alice, the only account');
    expect(find.text('Nothing here'), findsNothing, reason: 'The feed is not empty, it could not load');
  });

  testWidgets('Should show above the posts that an account is needed', (tester) async {
    await _show(
      tester,
      _Cache(_cached(_posts)),
      refresh: BackgroundRefreshState(toLoad: const {}, guestError: NoAccountAvailableException()),
    );

    expect(find.byType(ErrorCard, skipOffstage: false), findsOneWidget,
        reason: 'A pull without account would seem to do nothing');
  });
}
