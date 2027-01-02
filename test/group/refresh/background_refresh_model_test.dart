import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunks_changed.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/user.dart';

import '../../fixtures.dart';
import '../../helpers/recording_feed_cache.dart';
import '../../helpers/regulated_fetch.dart';
import '../../subscriptions/fixtures.dart';

final _posts = jsonEncode(fixture('SearchTimeline', 'flutter-or-dart-from-flutterdev', unstable: true).body);

FeedChunk _chunkOf(String name) => SharedSearchFeedChunk([account(name)], includeReplies: true, includeRetweets: true);

final _a = _chunkOf('a');
final _b = _chunkOf('b');

/// Refreshed as the loop starts, so that the feeds it is part of do not refresh on opening.
final _fresh = _chunkOf('fresh');

RefreshTimes _justRefreshed() => _refreshedAgo(const Duration(minutes: 1));

RefreshTimes _refreshedAgo(Duration ago) =>
    (refreshedAt: clock.now().subtract(ago), attemptedAt: clock.now().subtract(ago));

/// The background refresh of [feeds], against a scripted X.
class _Loop {
  final ScriptedX x;
  final RecordingFeedCache cache;
  final ShownFeedId shown = ShownFeedId()..showHomePage('feed');
  final List<UserWithExtra> authors = [];
  final accountsChanged = StreamController<void>.broadcast(sync: true);
  Map<String, List<FeedChunk>> feeds;
  Duration? refreshInterval = normalRhythmFloor;
  // Set to answer the reads of the feeds by hand
  Future<Map<String, List<FeedChunk>>> Function()? readFeeds;
  late final BackgroundRefreshModel model = BackgroundRefreshModel(
    cache: cache,
    fetch: x.fetch,
    accounts: () => x.accounts,
    accountsChanged: accountsChanged.stream,
    feeds: () => readFeeds?.call() ?? Future.value(feeds),
    shownFeed: shown,
    refreshInterval: () => refreshInterval,
    onAuthors: authors.addAll,
    random: Random(1),
  );

  _Loop(this.x, this.cache, this.feeds);

  void setAccounts(List<Account> accounts) {
    x.accounts = accounts;
    accountsChanged.add(null);
  }

  List<String> get askedChunks => x.sent.map((request) => request.uri.queryParameters['variables']!).map((variables) {
    final query = jsonDecode(variables)['rawQuery'] as String;
    return [_a, _b, _fresh].firstWhere((chunk) => (chunk as SearchFeedChunk).query == query).hash;
  }).toList();
}

_Loop _startLoop(
  FakeAsync async, {
  XAnswer? answer,
  Map<String, List<FeedChunk>>? feeds,
  Map<String, RefreshTimes> times = const {},
  AppLifecycleState? state = AppLifecycleState.resumed,
  List<Account>? accounts,
  bool refreshOnOpen = false,
  Duration? refreshInterval = normalRhythmFloor,
}) {
  final shownFeeds =
      feeds ??
      {
        followingFeedId: [_a, _b],
      };
  final loop = _Loop(
    ScriptedX(
      accounts: accounts,
      answer: answer ?? (_, _) => xResponse(200, body: _posts),
      random: Random(2),
    ),
    RecordingFeedCache(
      times: refreshOnOpen ? times : {...times, _fresh.hash: _justRefreshed()},
    ),
    refreshOnOpen ? shownFeeds : shownFeeds.map((feed, chunks) => MapEntry(feed, [...chunks, _fresh])),
  );
  loop.refreshInterval = refreshInterval;
  loop.model.start(state);
  addTearDown(loop.model.destroy);
  async.flushMicrotasks();
  return loop;
}

Duration _gap(_Loop loop, int first, int second) => loop.x.sent[second].at.difference(loop.x.sent[first].at);

/// Elapses [duration] while the user touches the screen every 30 s, so that the loop does not stop for idleness.
void _elapseActive(FakeAsync async, _Loop loop, Duration duration) {
  const step = Duration(seconds: 30);
  for (var left = duration; left > Duration.zero; left -= step) {
    loop.model.userActive();
    async.elapse(left < step ? left : step);
  }
}

void main() {
  group('F10 to F12: the refresh runs while the app is on screen', () {
    test('Should start from a cold start once the app shows', () {
      fakeAsync((async) {
        final loop = _startLoop(async, state: null);
        async.elapse(const Duration(minutes: 1));
        expect(loop.x.sent, isEmpty, reason: 'Android starts the app before it shows');

        loop.model.lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 1));

        expect(loop.x.sent, isNotEmpty, reason: 'The refresh starts as soon as the app shows');
      });
    });

    test('Should run while the app shows without the focus', () {
      fakeAsync((async) {
        final loop = _startLoop(async, state: AppLifecycleState.inactive);
        async.elapse(const Duration(seconds: 1));

        expect(loop.x.sent, isNotEmpty, reason: 'F10: a notification shade pulled down still shows the app');
      });
    });

    test('Should stop as soon as the app goes to the background', () {
      fakeAsync((async) {
        final loop = _startLoop(async);
        async.elapse(const Duration(seconds: 1));
        final sent = loop.x.sent.length;

        loop.model.lifecycleChanged(AppLifecycleState.paused);
        async.elapse(const Duration(minutes: 10));

        expect(loop.x.sent, hasLength(sent), reason: 'F11: nothing is sent while the app is in the background');
      });
    });

  });

  test('Should go on at its rhythm after a request X never answers', () {
    fakeAsync((async) {
      final loop = _startLoop(async, answer: (_, _) => Completer<http.Response>().future);
      _elapseActive(async, loop, const Duration(minutes: 4));

      expect(loop.cache.failedAttempts, isNotEmpty, reason: 'F20: a timeout counts as a failed attempt');
      expect(loop.x.sent.length, inInclusiveRange(3, 4), reason: 'A dead connection does not stop the loop for good');
    });
  });

  group('What an answer of X leaves', () {
    test('F69 Should store the posts, note the refresh and refresh the subscriptions of their authors', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.cache.firstPages.single.page.chains, isNotEmpty, reason: 'The posts go to the cache of the chunk');
        expect(loop.cache.refreshed.map((refresh) => refresh.hash), [_a.hash], reason: 'X answered the chunk');
        expect(loop.authors, isNotEmpty, reason: 'The names and pictures of the subscriptions follow their posts');
        expect(
          loop.cache.refreshed.single.hasUnrelatedPosts,
          isTrue,
          reason: 'F68: the chunk searches the account a, and X answered posts of other accounts',
        );
      });
    });

    test('F19 Should note a refresh when X answers without posts', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(200),
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.cache.refreshed.map((refresh) => refresh.hash), [
          _a.hash,
        ], reason: 'An answer without posts counts as a refresh');
        expect(loop.cache.failedAttempts, isEmpty, reason: 'X did answer');
      });
    });

    test('F20 Should note a failed attempt when X answers an error, and ask the other chunks first', () {
      fakeAsync((async) {
        final loop = _startLoop(async, answer: (_, _) => xResponse(500));
        _elapseActive(async, loop, const Duration(minutes: 4));

        expect(
          loop.cache.failedAttempts.first.hash,
          loop.askedChunks.first,
          reason: 'The chunk X failed to answer is noted as tried',
        );
        expect(
          loop.askedChunks.take(2).toSet(),
          hasLength(2),
          reason: 'A chunk in error is not asked again before the others',
        );
      });
    });

    test('F20 Should note nothing when the request cannot leave, and go on at the normal rhythm', () {
      fakeAsync((async) {
        var offline = true;
        final loop = _startLoop(
          async,
          answer: (_, _) => offline ? throw const SocketException('No network') : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        offline = false;
        _elapseActive(async, loop, const Duration(minutes: 4));

        expect(loop.cache.failedAttempts, isEmpty, reason: 'A request that never reached X is not an attempt');
        expect(
          _gap(loop, 0, 1),
          greaterThanOrEqualTo(normalRhythmFloor),
          reason: 'A request that could not leave still counts for the rhythm of the account',
        );
      });
    });

    test('F32 Should note nothing on a 429', () {
      fakeAsync((async) {
        final loop = _startLoop(async, answer: (_, _) => xResponse(429));
        async.elapse(const Duration(seconds: 1));

        expect(loop.cache.failedAttempts, isEmpty, reason: 'The refresh just waits for the end of the window');
        expect(loop.cache.refreshed, isEmpty, reason: 'X did not answer the chunk');
      });
    });

    test('F20 Should note a failed attempt when X answers an error without posts', () {
      fakeAsync((async) {
        final errors = jsonEncode({
          'data': {
            'search_by_raw_query': {
              'search_timeline': {
                'timeline': {'instructions': []},
              },
            },
          },
          'errors': [
            {'message': 'Something went wrong'},
          ],
        });
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(200, body: errors),
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.cache.failedAttempts.map((attempt) => attempt.hash), [
          _a.hash,
        ], reason: 'X listed an error instead of the posts');
        expect(loop.cache.refreshed, isEmpty, reason: 'The chunk was not refreshed');
      });
    });

    test('Should still note the answer of a chunk dropped from the feeds while it was asked', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => Future.delayed(const Duration(seconds: 5), () => xResponse(200, body: _posts)),
        );
        async.elapse(const Duration(seconds: 1));

        loop.feeds = {
          followingFeedId: [_b],
        };
        FeedChunksChanged.emit();
        async.elapse(const Duration(seconds: 5));

        expect(
          loop.cache.refreshed.map((refresh) => refresh.hash),
          contains(_a.hash),
          reason: 'The cache itself drops what no feed is made of anymore',
        );
      });
    });

    test('Should write nothing for an account deleted before X answered, and go on with the others', () {
      fakeAsync((async) {
        final alice = testAccount('alice');
        final loop = _startLoop(
          async,
          accounts: [alice, testAccount('bob')],
          answer: (_, account) => account?.id == alice.id
              ? Future.delayed(const Duration(seconds: 5), () => xResponse(200, body: _posts))
              : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        loop.x.accounts = [testAccount('bob')];
        _elapseActive(async, loop, const Duration(seconds: 90));

        expect(loop.cache.firstPages, hasLength(2), reason: 'Only the answers of bob are stored');
        expect(loop.cache.failedAttempts, isEmpty, reason: 'The answer of a deleted account is not a failure');
        expect(loop.x.sent, hasLength(3), reason: 'Bob goes on at his rhythm');
        expect(loop.x.sent.last.account, 'bob', reason: 'Bob takes the chunk alice was asking');
        expect(_gap(loop, 0, 1), Duration.zero, reason: 'F9: each account sends its own request, together');
      });
    });
  });

  group('The account of a planned request is checked again when its turn comes', () {
    Uri search() => Uri.https('x.com', searchTimelinePath);

    test('Should send nothing with an account X refused meanwhile', () {
      fakeAsync((async) {
        var refused = false;
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => refused ? xResponse(403) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 10));
        refused = true;
        loop.x.fetch.get(search());
        async.elapse(const Duration(minutes: 5));

        expect(loop.x.sent, hasLength(2), reason: 'F61: once X refused the account, the refresh no longer uses it');
      });
    });

    test('Should send nothing with an account left with the credits kept for the user', () {
      fakeAsync((async) {
        var credits = 50;
        final windowEnd = clock.now().add(const Duration(minutes: 15));
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) =>
              xResponse(200, body: _posts, remaining: credits, resetIn: windowEnd.difference(clock.now())),
        );
        async.elapse(const Duration(seconds: 10));
        credits = 10;
        loop.x.fetch.get(search());
        async.elapse(const Duration(minutes: 5));

        expect(loop.x.sent, hasLength(2), reason: 'F29: the last 10 credits of a window are left to the user');
      });
    });
  });

  group('The chunks of the feeds', () {
    test('Should keep the chunks of the latest reload when an older one ends last', () {
      fakeAsync((async) {
        final loop = _startLoop(async, feeds: {followingFeedId: []});
        final older = Completer<Map<String, List<FeedChunk>>>();
        final newer = Completer<Map<String, List<FeedChunk>>>();
        final reads = [older, newer];
        loop.readFeeds = () => reads.removeAt(0).future;

        FeedChunksChanged.emit();
        async.flushMicrotasks();
        FeedChunksChanged.emit();
        async.flushMicrotasks();
        newer.complete({
          followingFeedId: [_b],
        });
        async.flushMicrotasks();
        older.complete({
          followingFeedId: [_a],
        });
        async.elapse(const Duration(minutes: 1));

        expect(loop.askedChunks.toSet(), {_b.hash}, reason: 'An older reload does not bring back older chunks');
      });
    });
  });

  group('F8: a request of the user goes first', () {
    test('Should leave after a request of the user reserved while it waited', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
        );
        _elapseActive(async, loop, normalRhythmFloor - const Duration(seconds: 1));
        expect(loop.x.sent, hasLength(1), reason: 'The next request of the refresh waits for the normal rhythm');

        loop.x.fetch.get(Uri.https('x.com', '/i/api/graphql/q/SearchTimeline'));
        async.elapse(const Duration(seconds: 30));

        expect(
          _gap(loop, 1, 2),
          greaterThanOrEqualTo(const Duration(seconds: 2)),
          reason: 'The request of the user pushed the refresh back, as two searches of an account are spaced',
        );
      });
    });
  });

  test('Should make each chunk shared by several feeds one chunk to refresh', () {
    final chunks = refreshChunksOf({
      followingFeedId: [_a, _b],
      'group': [_a],
    });

    expect(
      {for (final chunk in chunks) chunk.hash: chunk.feeds},
      {
        _a.hash: {followingFeedId, 'group'},
        _b.hash: {followingFeedId},
      },
      reason: 'A chunk is asked once for all the feeds made of it',
    );
  });

  group('F34: an account added or deleted counts at once', () {
    test('Should send with an account added, at once', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          accounts: [],
          answer: (_, account) => account == null ? xResponse(401) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(minutes: 1));
        final asGuest = loop.x.sent.length;

        loop.setAccounts([testAccount('alice')]);
        async.elapse(const Duration(seconds: 1));

        expect(
          loop.x.sent.skip(asGuest).map((request) => request.account),
          contains('alice'),
          reason: 'F34: the refresh starts as soon as an account is added',
        );
      });
    });

    test('Should no longer send with a deleted account, and forget its quota', () {
      fakeAsync((async) {
        final alice = testAccount('alice');
        final bob = testAccount('bob');
        final loop = _startLoop(
          async,
          accounts: [alice, bob],
          answer: (_, _) => xResponse(200, body: _posts, remaining: 50, resetIn: const Duration(minutes: 15)),
        );
        async.elapse(const Duration(seconds: 1));

        loop.setAccounts([alice]);
        final sent = loop.x.sent.length;
        _elapseActive(async, loop, const Duration(minutes: 5));

        expect(loop.x.sent.skip(sent).map((request) => request.account).toSet(), {
          'alice',
        }, reason: 'A deleted account leaves the rotation at once');
        expect(
          loop.x.fetch.status.limitOf(AccountEndpoint(account: 'bob', endpoint: searchTimelinePath), clock.now()),
          isNull,
          reason: 'Nothing is kept of a deleted account',
        );
      });
    });

    test('Should drop the error of an account that logs in again', () {
      fakeAsync((async) {
        var failing = true;
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => failing ? xResponse(500) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        expect(loop.model.state.accountErrors.keys, ['alice'], reason: 'F55: X answered an error to alice');

        failing = false;
        loop.setAccounts([Account(id: 'new-csrf', authHeader: '{}', screenName: 'alice')]);

        expect(loop.model.state.accountErrors, isEmpty, reason: 'Logging in again clears the cards of the account');
      });
    });
  });

  group('F35: without account, one search is tried as a guest', () {
    test('Should try one guest search each time the app shows, and tell when it fails', () {
      fakeAsync((async) {
        final loop = _startLoop(async, accounts: [], answer: (_, _) => xResponse(401));
        async.elapse(const Duration(minutes: 5));
        expect(loop.x.sent, hasLength(1), reason: 'One guest search only, when the app shows');
        expect(
          loop.model.state.guestError,
          isA<NoAccountAvailableException>(),
          reason: 'The feed shows the card that asks for an account',
        );

        loop.model
          ..lifecycleChanged(AppLifecycleState.paused)
          ..lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 5));

        expect(loop.x.sent, hasLength(2), reason: 'Coming back to the app tries again');
      });
    });

    test('Should store the posts of a guest search that works', () {
      fakeAsync((async) {
        final loop = _startLoop(async, accounts: []);
        async.elapse(const Duration(seconds: 5));

        expect(loop.cache.firstPages.map((page) => page.hash), [_a.hash], reason: 'The first chunk of the feed loads');
        expect(loop.model.state.guestError, isNull, reason: 'Nothing failed');
      });
    });
  });

  group('F43, F55, F64: what the refresh tells the screens', () {
    test('Should tell once it read the chunks of the feeds', () {
      fakeAsync((async) {
        final loop = _startLoop(async, state: null);

        expect(loop.model.state.toLoad, isNotNull,
            reason: 'An empty feed then trusts the refresh to tell the chunks X never answered');
      });
    });

    test('Should tell the error of an account, and drop it once the account succeeds', () {
      fakeAsync((async) {
        var failing = true;
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => failing ? xResponse(503) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        expect(
          loop.model.state.accountErrors['alice']?.error,
          isA<HttpException>(),
          reason: 'F55: the card of the account shows the error of X',
        );

        failing = false;
        _elapseActive(async, loop, const Duration(minutes: 11));

        expect(loop.model.state.accountErrors, isEmpty, reason: 'F57: the card goes once the account succeeds');
      });
    });

    test('Should tell the error of a chunk apart from those of the accounts', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(404),
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.model.state.chunkErrors.keys, [_a.hash], reason: 'A chunk X does not find has its own card');
        expect(loop.model.state.accountErrors, isEmpty, reason: 'The account is fine');
      });
    });

    test('Should no longer wait for a chunk no account can load', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(403),
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.model.state.toLoad, isEmpty, reason: 'F43, F64: X refused the only account');
      });
    });
  });

  group('F34, F35, F43, F55, F57: the published state, case by case', () {
    test('Should try the guest search once a feed shows, when the app opened on another page', () {
      fakeAsync((async) {
        final loop = _Loop(
          ScriptedX(accounts: [], answer: (_, _) => xResponse(401), random: Random(2)),
          RecordingFeedCache(),
          {
            followingFeedId: [_a],
          },
        );
        loop.shown.showHomePage('trending');
        loop.model.start(AppLifecycleState.resumed);
        addTearDown(loop.model.destroy);
        async.elapse(const Duration(seconds: 5));
        expect(loop.x.sent, isEmpty, reason: 'No feed shows, so there is nothing to search');

        loop.shown.showHomePage('feed');
        async.elapse(const Duration(seconds: 5));
        loop.shown.showHomePage('trending');
        loop.shown.showHomePage('feed');
        async.elapse(const Duration(seconds: 5));

        expect(loop.x.sent, hasLength(1), reason: 'F35: one guest search once the feed shows, not one per change');
        expect(loop.model.state.guestError, isA<NoAccountAvailableException>(), reason: 'X refused the guest');
      });
    });

    test('Should drop the card that asks for an account once one is added', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          accounts: [],
          answer: (_, account) => account == null ? xResponse(401) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 5));

        loop.setAccounts([testAccount('alice')]);

        expect(loop.model.state.guestError, isNull, reason: 'An account is there now');
      });
    });

    test('Should tell a request that could not reach X as an error of its account', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => throw const SocketException('No network'),
        );
        async.elapse(const Duration(seconds: 1));

        expect(
          loop.model.state.accountErrors['alice']?.error,
          isA<SocketException>(),
          reason: 'F55: the card of the account says the network is down',
        );
      });
    });

    test('Should still wait for a chunk an account can load', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(503),
        );
        async.elapse(const Duration(seconds: 1));

        expect(loop.model.state.toLoad, {_a.hash}, reason: 'Alice can still load it');
      });
    });

    test('Should keep the error of an account until it succeeds on the type of request that failed', () {
      fakeAsync((async) {
        final community = CommunityFeedChunk(followedCommunity('dart'));
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [community, _a],
          },
          answer: (uri, _) => uri.path == communityTweetsPath
              ? xResponse(503)
              : Future.delayed(const Duration(seconds: 3), () => xResponse(200, body: _posts)),
        );
        async.elapse(const Duration(seconds: 20));

        expect(
          loop.model.state.accountErrors['alice']?.endpoint,
          communityTweetsPath,
          reason: 'F57: a search that works says nothing of the posts of a community',
        );
      });
    });
  });

  group('F34, F55, F57: errors that go, and errors that stay', () {
    final errorWithoutPosts = jsonEncode({
      'data': {
        'search_by_raw_query': {
          'search_timeline': {
            'timeline': {'instructions': []},
          },
        },
      },
      'errors': [
        {'message': 'Something went wrong'},
      ],
    });

    test('Should ask for an account when the guest search gets an error without posts', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          accounts: [],
          answer: (_, _) => xResponse(200, body: errorWithoutPosts),
        );
        async.elapse(const Duration(seconds: 5));

        expect(loop.model.state.guestError, isA<NoAccountAvailableException>(), reason: 'F35: X sent no posts');
      });
    });

    test('Should drop the error of a chunk once it loads', () {
      fakeAsync((async) {
        var missing = true;
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => missing ? xResponse(404) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        expect(loop.model.state.chunkErrors.keys, [_a.hash], reason: 'X did not find the chunk');

        missing = false;
        _elapseActive(async, loop, const Duration(minutes: 11));

        expect(loop.model.state.chunkErrors, isEmpty, reason: 'The card of a chunk stays until the chunk loads');
      });
    });

    test('Should not bring back the error of a login the user replaced since', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, account) => account?.id == 'new-csrf'
              ? xResponse(200, body: _posts)
              : Future.delayed(const Duration(seconds: 3), () => xResponse(500)),
        );
        async.elapse(const Duration(seconds: 1));
        loop.setAccounts([Account(id: 'new-csrf', authHeader: '{}', screenName: 'alice')]);
        async.elapse(const Duration(seconds: 5));

        expect(
          loop.model.state.accountErrors,
          isEmpty,
          reason: 'The error of the old login does not bring the card back',
        );
      });
    });

    test('Should keep the quota of an account that logs in again', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(200, body: _posts, remaining: 50, resetIn: const Duration(minutes: 15)),
        );
        async.elapse(const Duration(seconds: 1));

        loop.setAccounts([Account(id: 'new-csrf', authHeader: '{}', screenName: 'alice')]);

        expect(
          loop.x.fetch.status.limitOf(AccountEndpoint(account: 'alice', endpoint: searchTimelinePath), clock.now()),
          isNotNull,
          reason: 'X counts the credits of the account, whatever its login',
        );
      });
    });
  });

  group('F34, F35: an account added while the guest search runs', () {
    _Loop startAsGuest(FakeAsync async, XAnswer answer) => _startLoop(
      async,
      accounts: [],
      feeds: {
        followingFeedId: [_a],
      },
      answer: (uri, account) => account == null
          ? Future.delayed(const Duration(seconds: 3), () => answer(uri, null))
          : xResponse(200, body: _posts),
    );

    test('Should send with the account once the guest search ends, not before', () {
      fakeAsync((async) {
        final loop = startAsGuest(async, (_, _) => xResponse(200, body: _posts));
        async.elapse(const Duration(seconds: 1));
        loop.setAccounts([testAccount('alice')]);
        async.elapse(const Duration(seconds: 1));
        expect(
          loop.x.sent.where((request) => request.account == 'alice' && request.uri == loop.x.sent.first.uri),
          isEmpty,
          reason: 'The chunk is in flight as a guest',
        );

        _elapseActive(async, loop, const Duration(minutes: 4));

        expect(
          loop.x.sent.where((request) => request.account == 'alice' && request.uri == loop.x.sent.first.uri),
          isNotEmpty,
          reason: 'The chunk is asked again once the guest search ends',
        );
      });
    });

    test('Should not ask for an account when the guest search fails after one was added', () {
      fakeAsync((async) {
        final loop = startAsGuest(async, (_, _) => xResponse(401));
        async.elapse(const Duration(seconds: 1));
        loop.setAccounts([testAccount('alice')]);
        async.elapse(const Duration(seconds: 5));

        expect(loop.model.state.guestError, isNull, reason: 'An account was added meanwhile, so no card asks for one');
      });
    });
  });

  group('F55, F57: more errors', () {
    test('Should tell an error of X without posts as an error of the account', () {
      fakeAsync((async) {
        final errors = jsonEncode({
          'data': {
            'search_by_raw_query': {
              'search_timeline': {
                'timeline': {'instructions': []},
              },
            },
          },
          'errors': [
            {'message': 'Something went wrong'},
          ],
        });
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(200, body: errors),
        );
        async.elapse(const Duration(seconds: 1));

        expect(
          loop.model.state.accountErrors.keys,
          ['alice'],
          reason: 'An error X writes in its answer may come from the account, so its one card names it',
        );
        expect(loop.model.state.chunkErrors, isEmpty, reason: 'Nothing says the chunk is at fault');
      });
    });
  });

  group('F57, F58: the card of an error goes, and Retry sends its request again', () {
    test('F57 Should drop the error of an account once a request of the user succeeds on the same type', () {
      fakeAsync((async) {
        var failing = true;
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => failing ? xResponse(503) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        expect(loop.model.state.accountErrors.keys, ['alice'], reason: 'X answered an error to alice');

        failing = false;
        loop.x.fetch.get(Uri.https('x.com', searchTimelinePath));
        async.elapse(const Duration(seconds: 5));

        expect(loop.model.state.accountErrors, isEmpty, reason: 'A search of the user worked with alice');
      });
    });

    test('F58 Should send the failed request again with its account, and drop its card once it works', () {
      fakeAsync((async) {
        var failing = true;
        final loop = _startLoop(
          async,
          accounts: [testAccount('alice'), testAccount('bob')],
          feeds: {
            followingFeedId: [_a, _b],
          },
          answer: (_, account) => failing && account?.screenName == 'bob' ? xResponse(503) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        final failure = loop.model.state.accountErrors['bob']!;
        final sent = loop.x.sent.length;

        failing = false;
        loop.model.retry(failure);
        expect(loop.model.state.retrying, {failure.hash}, reason: 'The button waits for its request');
        async.elapse(const Duration(seconds: 15));

        expect(loop.x.sent[sent].account, 'bob', reason: 'Retry sends with the account that failed');
        expect(loop.model.state.accountErrors, isEmpty, reason: 'The request worked, so the card goes');
        expect(loop.model.state.retrying, isEmpty, reason: 'The button is back');
      });
    });

    test('F58 Should keep the card of a retry that fails again, with the number of its own request', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          accounts: [testAccount('alice'), testAccount('bob')],
          feeds: {
            followingFeedId: [_a, _b],
          },
          answer: (_, account) => account?.screenName == 'bob' ? xResponse(503) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        final failure = loop.model.state.accountErrors['bob']!;
        final attempts = loop.cache.failedAttempts.length;

        loop.model.retry(failure);
        async.elapse(const Duration(seconds: 15));

        final again = loop.model.state.accountErrors['bob'];
        expect(again, isNotNull, reason: 'X failed the retry too, so the card stays');
        expect(again!.sent, greaterThan(failure.sent), reason: 'The card keeps the number of the retry');
        expect(loop.cache.failedAttempts.length, attempts + 1, reason: 'The failed retry is noted as an attempt');
      });
    });

    test('Should send one request per chunk while a retry is on its way', () {
      fakeAsync((async) {
        var slow = false;
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) =>
              slow ? Future.delayed(const Duration(seconds: 28), () => xResponse(503)) : xResponse(503),
        );
        async.elapse(const Duration(seconds: 1));
        _elapseActive(async, loop, normalRhythmFloor - const Duration(seconds: 10));
        final sent = loop.x.sent.length;

        slow = true;
        loop.model.retry(loop.model.state.accountErrors['alice']!);
        // The refresh would ask the chunk again 3 min after its first request, while the retry waits for X
        async.elapse(const Duration(seconds: 27));

        expect(loop.model.state.retrying, isNotEmpty, reason: 'X has not answered the retry yet');
        expect(loop.x.sent.length, sent + 1, reason: 'Only the retry asks the chunk until it is answered');
      });
    });

    test('Should drop the cards of the chunks of a deleted account', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(404),
        );
        async.elapse(const Duration(seconds: 1));
        expect(loop.model.state.chunkErrors, isNotEmpty, reason: 'X did not find the chunk');

        loop.setAccounts([]);

        expect(loop.model.state.chunkErrors, isEmpty, reason: 'A deleted account takes its cards away');
      });
    });

    test('F57 Should keep the error of an account when the success came from a request sent before it', () {
      fakeAsync((async) {
        var requests = 0;
        final loop = _startLoop(
          async,
          state: AppLifecycleState.paused,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => ++requests == 1
              ? Future.delayed(const Duration(seconds: 10), () => xResponse(200))
              : xResponse(503),
        );
        loop.x.fetch.get(Uri.https('x.com', searchTimelinePath));
        async.elapse(const Duration(seconds: 1));
        loop.model.lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 15));

        expect(loop.model.state.accountErrors.keys, ['alice'],
            reason: 'The search of the user left before the refresh failed, so it says nothing of that failure');
      });
    });
  });

  group('The interval the user picked', () {
    _Loop loadedLoop(FakeAsync async) => _startLoop(
      async,
      times: {_a.hash: _refreshedAgo(const Duration(minutes: 5)), _b.hash: _refreshedAgo(const Duration(minutes: 5))},
    );

    test('Should refresh at the interval while the user reads', () {
      fakeAsync((async) {
        final loop = loadedLoop(async)..refreshInterval = const Duration(minutes: 5);
        loop.model.refreshIntervalChanged();
        _elapseActive(async, loop, const Duration(minutes: 16));

        expect(loop.x.sent, hasLength(3), reason: 'One search every 5 minutes, a little more with the random extra');
        expect(_gap(loop, 0, 1), greaterThanOrEqualTo(const Duration(minutes: 5)), reason: 'Never before the interval');
      });
    });

    test('Should drop the search already planned once the user turns the refresh off', () {
      fakeAsync((async) {
        final loop = loadedLoop(async);
        _elapseActive(async, loop, const Duration(minutes: 3));
        final sent = loop.x.sent.length;
        expect(sent, greaterThan(0), reason: 'The loop runs by default');

        loop.refreshInterval = null;
        loop.model.refreshIntervalChanged();
        _elapseActive(async, loop, const Duration(minutes: 30));

        expect(loop.x.sent, hasLength(sent), reason: 'The feed no longer refreshes by itself');
      });
    });

    test('Should send nothing by itself with Never, even for a feed never loaded', () {
      fakeAsync((async) {
        final loop = _startLoop(async, refreshOnOpen: true, refreshInterval: null);
        _elapseActive(async, loop, const Duration(minutes: 15));
        loop.model
          ..lifecycleChanged(AppLifecycleState.paused)
          ..lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 5));

        expect(loop.x.sent, isEmpty, reason: 'Opening the feed, reading it and coming back to it are no pull');
        expect(loop.model.state.toLoad, isEmpty, reason: 'Nothing loads, so no skeleton should show');
        expect(loop.model.state.awaitingPull, {_a.hash, _b.hash}, reason: 'The feed should tell to pull it');
      });
    });

    test('Should tell to pull the chunks left when the next search is minutes away', () {
      fakeAsync((async) {
        final loop = _startLoop(async, refreshOnOpen: true, refreshInterval: const Duration(minutes: 5));
        async.elapse(const Duration(seconds: 5));

        expect(loop.x.sent, hasLength(1), reason: 'The opening loads one chunk');
        expect(loop.model.state.toLoad, isEmpty, reason: 'A skeleton would show for minutes');
        expect(loop.model.state.awaitingPull, hasLength(1), reason: 'A pull loads the other chunk at once');
      });
    });

    test('Should send no guest search by itself with Never', () {
      fakeAsync((async) {
        final loop = _startLoop(async, accounts: [], refreshInterval: null);
        async.elapse(const Duration(seconds: 5));

        expect(loop.x.sent, isEmpty, reason: 'Without account too, only a pull searches');
        expect(loop.model.state.awaitingPull, contains(_a.hash), reason: 'A pull searches as a guest');
      });
    });

    test('Should load one chunk per pull with Never, and nothing more', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          refreshInterval: null,
          answer: (_, _) => Future.delayed(const Duration(seconds: 5), () => xResponse(200, body: _posts)),
        );

        loop.model.refreshFeed({_a.hash, _b.hash});
        async.elapse(const Duration(seconds: 1));
        expect(loop.model.state.toLoad, {_a.hash}, reason: 'The skeleton shows while X has not answered');
        expect(loop.model.state.awaitingPull, {_b.hash}, reason: 'The other chunk waits for the next pull');

        _elapseActive(async, loop, const Duration(minutes: 15));
        expect(loop.x.sent, hasLength(1), reason: 'The pull does not start the loop');
        expect(loop.model.state.toLoad, isEmpty, reason: 'Nothing loads anymore');
      });
    });
  });

  group('X suspends accounts that search too often', () {
    test('Should send at most one request of an account every minute, even with a cold cache', () {
      fakeAsync((async) {
        final loop = _startLoop(async, feeds: {followingFeedId: List.generate(10, (i) => _chunkOf('c$i'))});
        _elapseActive(async, loop, const Duration(minutes: 15));

        expect(loop.x.sent.length, greaterThan(1), reason: 'The refresh goes on while the user reads');
        expect(loop.x.sent.length, lessThanOrEqualTo(15), reason: 'No burst catches up the chunks never loaded');
        expect(
          List.generate(loop.x.sent.length - 1, (i) => _gap(loop, i, i + 1)),
          everyElement(greaterThanOrEqualTo(normalRhythmFloor)),
          reason: 'Two background requests of an account are a minute apart',
        );
      });
    });

    test('Should send nothing for the chunks of a feed that is not shown', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
            'group': [_b],
          },
        );
        _elapseActive(async, loop, const Duration(minutes: 15));

        expect(loop.askedChunks, contains(_a.hash), reason: 'The shown feed is refreshed');
        expect(loop.askedChunks, isNot(contains(_b.hash)), reason: 'A feed in another tab or closed waits to show');
      });
    });

    test('Should send nothing once the screen was not touched for 2 minutes, and send again on a touch', () {
      fakeAsync((async) {
        final loop = _startLoop(async);
        async.elapse(const Duration(minutes: 15));
        expect(loop.x.sent, hasLength(2), reason: 'Nobody touched the screen since the app showed');

        loop.model.userActive();
        async.elapse(const Duration(seconds: 1));

        expect(loop.x.sent, hasLength(3), reason: 'A touch says someone reads again, and the next request is due');
      });
    });

    test('Should ask nothing more on its own with an account X says is suspended', () {
      fakeAsync((async) {
        final suspended = jsonEncode({
          'errors': [
            {'message': 'InvalidArgument: ProductDisabled: Closed gate (LatestTabSrpDenySuspendedUsers)'},
          ],
        });
        final loop = _startLoop(async, refreshOnOpen: true, answer: (_, _) => xResponse(200, body: suspended));
        _elapseActive(async, loop, const Duration(minutes: 15));
        loop.model.lifecycleChanged(AppLifecycleState.paused);
        async.elapse(const Duration(minutes: 15));
        loop.model.lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 15));

        expect(loop.x.sent, hasLength(1), reason: 'Every search would fail, and a suspended account should stay quiet');
      });
    });

    test('Should tell an error X writes in its answer as an error of the account, as for a suspended one', () {
      fakeAsync((async) {
        final suspended = jsonEncode({
          'data': {
            'search_by_raw_query': {
              'search_timeline': {
                'timeline': {'instructions': []},
              },
            },
          },
          'errors': [
            {'message': 'ProductDisabled'},
          ],
        });
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [_a],
          },
          answer: (_, _) => xResponse(200, body: suspended),
        );
        async.elapse(const Duration(seconds: 1));

        expect(
          loop.model.state.accountErrors['alice']?.error,
          isA<XApiError>(),
          reason: 'X answers ProductDisabled to every search of a suspended account',
        );
        expect(loop.model.state.chunkErrors, isEmpty, reason: 'The chunk is not at fault');
      });
    });
  });

  group('Opening a feed refreshes one of its chunks', () {
    test('Should leave a feed of one chunk to the pulls of the user, even late', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          feeds: {
            followingFeedId: [_a],
          },
          times: {_a.hash: _refreshedAgo(const Duration(hours: 8))},
        );
        _elapseActive(async, loop, const Duration(minutes: 30));
        expect(loop.x.sent, isEmpty, reason: 'A pull would ask the same posts again a moment later');

        loop.model.refreshFeed({_a.hash});
        async.elapse(const Duration(seconds: 1));

        expect(loop.askedChunks, [_a.hash], reason: 'The pull refreshes the whole feed');
      });
    });

    test('Should load once a feed of one chunk that never loaded', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          feeds: {
            followingFeedId: [_a],
          },
        );
        _elapseActive(async, loop, const Duration(minutes: 30));

        expect(loop.askedChunks, [_a.hash], reason: 'It would stay empty otherwise');
      });
    });

    test('Should send the search of the feed the user goes to at once, whatever the loop just sent', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          feeds: {
            followingFeedId: [_a, _fresh],
            'group': [_b],
          },
        );
        async.elapse(const Duration(seconds: 1));

        loop.shown.showHomePage('group-group');
        async.elapse(const Duration(seconds: 10));

        expect(loop.askedChunks, [_a.hash, _b.hash], reason: 'The group opens on fresh posts');
      });
    });

    test('Should send nothing when the user comes back to a feed asked less than 10 minutes ago', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          feeds: {
            followingFeedId: [_a],
            'group': [_b],
          },
        );
        for (final page in ['group-group', 'feed', 'group-group', 'feed']) {
          async.elapse(const Duration(seconds: 20));
          loop.shown.showHomePage(page);
        }
        async.elapse(const Duration(seconds: 20));

        expect(loop.x.sent, hasLength(2), reason: 'Going back and forth between tabs sends no search');
      });
    });

    test('Should refresh the feed again when the app comes back after 10 minutes', () {
      fakeAsync((async) {
        final loop = _startLoop(async, refreshOnOpen: true);
        async.elapse(const Duration(seconds: 1));
        loop.model.lifecycleChanged(AppLifecycleState.paused);
        async.elapse(const Duration(hours: 8));
        expect(loop.x.sent, hasLength(1), reason: 'Nothing leaves while the app is away');

        loop.model.lifecycleChanged(AppLifecycleState.resumed);
        async.elapse(const Duration(seconds: 1));

        expect(loop.x.sent, hasLength(2), reason: 'The feed of last night is late in the morning');
      });
    });

    test('Should hold the loop for a minute after the search of the opening', () {
      fakeAsync((async) {
        final loop = _startLoop(async, refreshOnOpen: true);
        _elapseActive(async, loop, const Duration(seconds: 90));

        expect(loop.askedChunks, [_a.hash, _b.hash], reason: 'The loop goes on with the other chunk');
        expect(_gap(loop, 0, 1), greaterThanOrEqualTo(normalRhythmFloor), reason: 'No burst when a feed opens');
      });
    });
  });

  group('A pull refreshes one chunk', () {
    Set<String> hashesOf(List<FeedChunk> chunks) => chunks.map((chunk) => chunk.hash).toSet();

    test('Should ask the next chunk at each pull', () {
      fakeAsync((async) {
        final loop = _startLoop(async);
        async.elapse(const Duration(seconds: 1));
        final first = loop.askedChunks.single;
        for (var i = 0; i < 2; i++) {
          loop.model.refreshFeed(hashesOf([_a, _b, _fresh]));
          async.elapse(const Duration(seconds: 11));
        }

        expect(loop.askedChunks.toSet(), hashesOf([_a, _b, _fresh]), reason: 'Three searches cover three chunks');
        expect(loop.askedChunks.first, first, reason: 'The loop had sent the first one');
      });
    });

    test('Should ask another chunk than those the loop asked since the last pull', () {
      fakeAsync((async) {
        final loop = _startLoop(async);
        _elapseActive(async, loop, const Duration(seconds: 70));
        final asked = loop.askedChunks;
        expect(asked.toSet(), hasLength(2), reason: 'Test setup: the loop asked two of the three chunks');

        loop.model.refreshFeed(hashesOf([_a, _b, _fresh]));
        async.elapse(const Duration(seconds: 11));

        expect(asked, isNot(contains(loop.askedChunks.last)), reason: 'The pull adds the third chunk to the two in cache');
      });
    });

    test('Should ask X even when every chunk is fresh', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [],
          },
        );
        async.elapse(const Duration(seconds: 1));
        expect(loop.x.sent, isEmpty, reason: 'The only chunk of the feed was just refreshed');

        loop.model.refreshFeed({_fresh.hash});
        async.elapse(const Duration(seconds: 1));

        expect(loop.askedChunks, [_fresh.hash], reason: 'A pull always asks for the latest posts');
      });
    });

    test('Should end once the posts are stored', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [],
          },
          answer: (_, _) => Future.delayed(const Duration(seconds: 3), () => xResponse(200, body: _posts)),
        );
        bool? answered;
        loop.model.refreshFeed({_fresh.hash}).then((value) => answered = value);
        async.elapse(const Duration(seconds: 2));
        expect(answered, isNull, reason: 'The pull shows its loading until X answers');

        async.elapse(const Duration(seconds: 2));

        expect(answered, isTrue, reason: 'X answered');
        expect(loop.cache.firstPages, hasLength(1), reason: 'The list can be built with the new posts');
      });
    });

    test('Should wait for the search of the opening rather than send another', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          answer: (_, _) => Future.delayed(const Duration(seconds: 3), () => xResponse(200, body: _posts)),
        );
        bool? answered;
        loop.model.refreshFeed(hashesOf([_a, _b])).then((value) => answered = value);
        async.elapse(const Duration(seconds: 5));

        expect(answered, isTrue, reason: 'The search on its way brings the posts of the pull');
        expect(loop.x.sent, hasLength(1), reason: 'Opening a feed and pulling it at once sends one search');
      });
    });

    test('Should tell when X did not answer, a rate limit included', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          feeds: {
            followingFeedId: [],
          },
          answer: (_, _) => xResponse(429, remaining: 0, resetIn: const Duration(minutes: 5)),
        );
        bool? answered;
        loop.model.refreshFeed({_fresh.hash}).then((value) => answered = value);
        async.elapse(const Duration(seconds: 1));

        expect(answered, isFalse, reason: 'The user pulled for nothing');
        expect(loop.model.state.accountErrors.keys, ['alice'], reason: 'A card says why');
      });
    });

    test('Should hold the loop for a minute', () {
      fakeAsync((async) {
        final loop = _startLoop(async);
        _elapseActive(async, loop, const Duration(seconds: 50));
        loop.model.refreshFeed(hashesOf([_a, _b]));
        _elapseActive(async, loop, const Duration(minutes: 2));

        expect(_gap(loop, 1, 2), greaterThanOrEqualTo(normalRhythmFloor), reason: 'The pull took the turn of the loop');
      });
    });
  });

  group('The refresh sends no more searches than agreed', () {
    test('Should wait a minute after the last search of the session before', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          times: {_a.hash: _refreshedAgo(const Duration(seconds: 5)), _b.hash: _refreshedAgo(const Duration(hours: 1))},
        );
        async.elapse(const Duration(seconds: 50));
        expect(loop.x.sent, isEmpty, reason: 'Closing the app does not reset the pace');

        async.elapse(const Duration(seconds: 10));

        expect(loop.askedChunks, [_b.hash], reason: 'The loop goes on a minute after the last search');
      });
    });

    test('Should send one search when a feed opens, whatever the number of accounts', () {
      fakeAsync((async) {
        final loop = _startLoop(async, refreshOnOpen: true, accounts: [testAccount('alice'), testAccount('bob')]);
        _elapseActive(async, loop, const Duration(seconds: 50));

        expect(loop.x.sent, hasLength(1), reason: 'The loop of the second account waits for its minute too');
      });
    });

    test('Should not search at each edit of the feed', () {
      fakeAsync((async) {
        final loop = _startLoop(async, refreshOnOpen: true, feeds: {followingFeedId: [_a]});
        async.elapse(const Duration(seconds: 1));
        for (final chunk in [_b, _fresh]) {
          loop.feeds = {followingFeedId: [chunk]};
          FeedChunksChanged.emit();
          async.elapse(const Duration(seconds: 5));
        }
        expect(loop.askedChunks, [_a.hash], reason: 'Following several accounts in a row sends no burst');

        _elapseActive(async, loop, const Duration(minutes: 5));

        expect(loop.askedChunks, [_a.hash, _fresh.hash], reason: 'The feed as it is now loads once, a minute later');
      });
    });
  });

  group('A gesture of the user always does something', () {
    test('Should note no attempt for a pull that could not leave', () {
      fakeAsync((async) {
        final loop = _startLoop(async, answer: (_, _) => throw const SocketException('No network'));
        loop.model.refreshFeed({_a.hash});
        async.elapse(const Duration(seconds: 15));

        expect(loop.cache.failedAttempts, isEmpty, reason: 'F20: nothing reached X, so the chunk keeps its place');
      });
    });

    test('Should tell a pull that joins the search of the opening about its rate limit', () {
      fakeAsync((async) {
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          answer: (_, _) => Future.delayed(const Duration(seconds: 3), () => xResponse(429)),
        );
        loop.model.refreshFeed({_a.hash, _b.hash});
        async.elapse(const Duration(seconds: 5));

        expect(loop.model.state.accountErrors.values.single.error, isA<HttpException>(),
            reason: 'The user pulled, so the card says why nothing came');
      });
    });

    test('Should pull the chunks of a feed edited just before', () {
      fakeAsync((async) {
        final loop = _startLoop(async, feeds: {followingFeedId: []});
        loop.feeds = {followingFeedId: [_b]};
        FeedChunksChanged.emit();
        loop.model.refreshFeed({_b.hash});
        async.elapse(const Duration(seconds: 1));

        expect(loop.askedChunks, [_b.hash], reason: 'The pull waits for the chunks to be read again');
      });
    });

    test('Should retry with another chunk when the one that failed left the feeds', () {
      fakeAsync((async) {
        var failing = true;
        final loop = _startLoop(
          async,
          refreshOnOpen: true,
          feeds: {followingFeedId: [_a]},
          answer: (_, _) => failing ? xResponse(503) : xResponse(200, body: _posts),
        );
        async.elapse(const Duration(seconds: 1));
        loop.feeds = {followingFeedId: [_b]};
        FeedChunksChanged.emit();
        async.flushMicrotasks();
        failing = false;

        loop.model.retry(loop.model.state.accountErrors['alice']!);
        async.elapse(const Duration(seconds: 15));

        expect(loop.askedChunks, [_a.hash, _b.hash], reason: 'The button sends a search');
        expect(loop.model.state.accountErrors, isEmpty, reason: 'The account works again');
      });
    });

    test('Should drop the card of a retry when nothing is left to ask', () {
      fakeAsync((async) {
        final loop = _startLoop(async, feeds: {followingFeedId: []}, answer: (_, _) => xResponse(503));
        loop.model.refreshFeed({_fresh.hash});
        async.elapse(const Duration(seconds: 1));
        loop.shown.showHomePage('trending');
        loop.feeds = {};
        FeedChunksChanged.emit();
        async.flushMicrotasks();

        loop.model.retry(loop.model.state.accountErrors['alice']!);

        expect(loop.model.state.accountErrors, isEmpty, reason: 'A button that does nothing would stay for good');
      });
    });
  
    test('Should pull the chunks of a feed edited again while the pull waited', () {
      fakeAsync((async) {
        final loop = _startLoop(async, feeds: {followingFeedId: []});
        final reads = [Completer<Map<String, List<FeedChunk>>>(), Completer<Map<String, List<FeedChunk>>>()];
        final pending = [...reads];
        loop.readFeeds = () => pending.removeAt(0).future;
        FeedChunksChanged.emit();
        async.flushMicrotasks();
        loop.model.refreshFeed({_b.hash});
        FeedChunksChanged.emit();
        async.flushMicrotasks();
        reads.first.complete({});
        async.flushMicrotasks();
        reads.last.complete({followingFeedId: [_b]});
        async.elapse(const Duration(seconds: 1));

        expect(loop.askedChunks, [_b.hash], reason: 'The pull waits for the latest chunks');
      });
    });
  });

  test('Should load a feed of one chunk after a login that follows a refusal', () {
    fakeAsync((async) {
      var refused = true;
      final loop = _startLoop(
        async,
        refreshOnOpen: true,
        feeds: {followingFeedId: [_a]},
        answer: (_, _) => refused ? xResponse(401) : xResponse(200, body: _posts),
      );
      async.elapse(const Duration(seconds: 5));
      refused = false;
      loop.setAccounts([Account(id: 'new-csrf', authHeader: '{}', screenName: 'alice')]);
      _elapseActive(async, loop, const Duration(minutes: 3));

      expect(loop.askedChunks, [_a.hash, _a.hash], reason: 'The feed would show its loading without end otherwise');
    });
  });

  test('Should send one guest search at a time when the app comes back', () {
    fakeAsync((async) {
      final loop = _startLoop(
        async,
        accounts: [],
        answer: (_, _) => Future.delayed(const Duration(seconds: 10), () => xResponse(401)),
      );
      async.elapse(const Duration(seconds: 1));
      loop.model
        ..lifecycleChanged(AppLifecycleState.paused)
        ..lifecycleChanged(AppLifecycleState.resumed);
      async.elapse(const Duration(seconds: 5));

      expect(loop.x.sent, hasLength(1), reason: 'F9: the search of the chunk is still on its way');
    });
  });
}
