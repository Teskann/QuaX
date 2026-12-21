import 'dart:io' show HttpDate;
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';
import 'package:quax/group/refresh/background_refresh_scheduler.dart';

const _search = '/SearchTimeline';
final _now = DateTime(2026, 12, 21, 12);
final _alice = Account(id: 'csrf-alice', authHeader: '{}', screenName: 'alice');
final _bob = Account(id: 'csrf-bob', authHeader: '{}', screenName: 'bob');

RefreshChunk _chunk(String hash, Set<String> feeds) => RefreshChunk(hash, _search, feeds);

RefreshTimes _refreshedAgo(Duration ago) => (refreshedAt: _now.subtract(ago), attemptedAt: _now.subtract(ago));

RefreshState _state({
  required List<RefreshChunk> chunks,
  Map<String, RefreshTimes> times = const {},
  Set<String> chunksInFlight = const {},
  Set<String> accountsInFlight = const {},
  String? shownFeed = '-1',
  Set<String> tabFeeds = const {'-1'},
  Set<String> catchUpChunks = const {},
  List<Account>? accounts,
  AccountEndpointStatus? status,
  RequestRegulator? regulator,
  CatchUpBudget? budget,
  DateTime? now,
}) => RefreshState(
  chunks: chunks,
  times: times,
  chunksInFlight: chunksInFlight,
  accountsInFlight: accountsInFlight,
  shownFeed: shownFeed,
  tabFeeds: tabFeeds,
  catchUpChunks: catchUpChunks,
  accounts: accounts ?? [_alice],
  endpointStatus: status ?? AccountEndpointStatus(),
  regulator: regulator ?? RequestRegulator.unthrottled(),
  catchUpBudget: budget ?? CatchUpBudget(),
  now: now ?? _now,
);

/// An answer of X with [remaining] credits in a window ending at [resetAt].
http.Response _answer(int status, {required int remaining, required DateTime resetAt, required DateTime sentAt}) =>
    http.Response(
      '{}',
      status,
      headers: {
        'date': HttpDate.format(sentAt),
        'x-rate-limit-remaining': '$remaining',
        'x-rate-limit-reset': '${resetAt.millisecondsSinceEpoch ~/ 1000}',
      },
    );

void main() {
  String? plannedHash(RefreshState state) => planNextRefresh(state, Random(1))?.chunk.hash;

  group('F15: the late chunks of the shown feed go first, the ones never loaded first', () {
    test('Should refresh a chunk never loaded of the shown feed before its other late chunks', () {
      final state = _state(
        chunks: [
          _chunk('late', {'-1'}),
          _chunk('new', {'-1'}),
        ],
        times: {'late': _refreshedAgo(const Duration(hours: 1))},
      );

      expect(plannedHash(state), 'new', reason: 'A chunk never loaded has nothing to show at all');
    });

    test('Should refresh the late chunks of the shown feed before those of the other tabs', () {
      final state = _state(
        chunks: [
          _chunk('tab', {'group'}),
          _chunk('shown', {'-1'}),
        ],
        times: {'tab': _refreshedAgo(const Duration(hours: 2)), 'shown': _refreshedAgo(const Duration(minutes: 20))},
        tabFeeds: {'-1', 'group'},
      );

      expect(plannedHash(state), 'shown', reason: 'The user reads the shown feed');
    });

    test('Should refresh the late chunks of the other tabs before the chunks of feeds out of tabs', () {
      final state = _state(
        chunks: [
          _chunk('outside', {'other'}),
          _chunk('tab', {'group'}),
        ],
        times: {'outside': _refreshedAgo(const Duration(hours: 2)), 'tab': _refreshedAgo(const Duration(minutes: 20))},
        tabFeeds: {'-1', 'group'},
      );

      expect(plannedHash(state), 'tab', reason: 'The user may switch to a tab at any time');
    });
  });

  group('F16: otherwise the chunk refreshed longest ago goes first', () {
    test('Should refresh the chunk refreshed longest ago when none is late', () {
      final state = _state(
        chunks: [
          _chunk('recent', {'-1'}),
          _chunk('older', {'-1'}),
        ],
        times: {
          'recent': _refreshedAgo(const Duration(minutes: 1)),
          'older': _refreshedAgo(const Duration(minutes: 5)),
        },
      );

      expect(plannedHash(state), 'older', reason: 'Its posts are the stalest');
    });
  });

  group('F20: a chunk X answered with an error waits like a refreshed one', () {
    test('Should not count a chunk that just failed as late', () {
      final times = (refreshedAt: _now.subtract(const Duration(hours: 1)), attemptedAt: _now);

      expect(isLate(times, _now), isFalse, reason: 'Asking again at each turn would block the loop on it');
      expect(isLate(times, _now.add(lateAfter)), isTrue, reason: 'After 10 minutes it is tried again');
    });

    test('Should count a time in the future as late', () {
      final times = (refreshedAt: _now.add(const Duration(days: 1)), attemptedAt: _now.add(const Duration(days: 1)));

      expect(isLate(times, _now), isTrue, reason: 'A clock set back should not stop the refresh of a chunk for a day');
    });
  });

  group('F16: a chunk whose times lie in the future', () {
    test('Should refresh first a chunk whose last refresh lies in the future', () {
      final future = _now.add(const Duration(days: 1));
      final state = _state(
        chunks: [
          _chunk('old', {'-1'}),
          _chunk('future', {'-1'}),
        ],
        times: {'old': _refreshedAgo(const Duration(hours: 1)), 'future': (refreshedAt: future, attemptedAt: future)},
      );

      expect(plannedHash(state), 'future', reason: 'A clock set back should not leave a chunk last for a day');
    });
  });

  group('F15, F29: a chunk waiting for the quota of its type gives way', () {
    test('Should refresh a chunk of another type while the first one waits for its quota', () {
      final status = AccountEndpointStatus()
        ..record(
          const AccountEndpoint(account: 'alice', endpoint: _search),
          _answer(200, remaining: 10, resetAt: _now.add(const Duration(minutes: 10)), sentAt: _now),
          sent: 1,
          now: _now,
          loginId: _alice.id,
        );
      final community = RefreshChunk('community', '/CommunityTweetsTimeline', {'-1'});
      final state = _state(
        chunks: [
          _chunk('search', {'-1'}),
          community,
        ],
        status: status,
      );

      expect(plannedHash(state), 'community', reason: 'Only the reserve of searches is left, communities have credits');
    });
  });

  group('F9: an account never has two background requests in flight', () {
    test('Should not plan for an account or a chunk in flight', () {
      final state = _state(
        chunks: [
          _chunk('busy', {'-1'}),
          _chunk('free', {'-1'}),
        ],
        chunksInFlight: {'busy'},
        accounts: [_alice, _bob],
        accountsInFlight: {'alice'},
      );

      final plan = planNextRefresh(state, Random(1));

      expect(plan?.chunk.hash, 'free', reason: 'A chunk is never asked for twice at the same time');
      expect(plan?.account, _bob, reason: 'Alice already has a background request in flight');
    });
  });

  group('F23, F24, F26: a catch-up refreshes its chunks at the minimal gap, until none is left', () {
    test('Should catch up at the pace of the regulator, not of the normal rhythm', () {
      final regulator = RequestRegulator(Random(2));
      regulator.reserve(const AccountEndpoint(account: 'alice', endpoint: _search), RequestOrigin.background, _now);
      final state = _state(
        chunks: [
          _chunk('late', {'-1'}),
        ],
        catchUpChunks: {'late'},
        regulator: regulator,
      );

      final plan = planNextRefresh(state, Random(1))!;

      expect(plan.mode, RefreshMode.catchUp, reason: 'The chunk is in the catch-up');
      expect(
        plan.start.difference(_now),
        lessThanOrEqualTo(const Duration(seconds: 10)),
        reason: 'A catch-up only waits the minimal gap, not 29 s',
      );
    });

    test('Should go back to the normal rhythm once the catch-up has no chunk left', () {
      final state = _state(
        chunks: [
          _chunk('late', {'-1'}),
        ],
      );

      expect(planNextRefresh(state, Random(1))?.mode, RefreshMode.normal, reason: 'Nothing is left to catch up');
    });

    test('Should leave out of the catch-up a chunk refreshed meanwhile', () {
      final state = _state(
        chunks: [
          _chunk('done', {'-1'}),
        ],
        times: {'done': _refreshedAgo(const Duration(minutes: 1))},
        catchUpChunks: {'done'},
      );

      expect(
        planNextRefresh(state, Random(1))?.mode,
        RefreshMode.normal,
        reason: 'A request of the user already brought its posts',
      );
    });

    test('Should leave out of the catch-up the chunks of a feed no longer shown nor in a tab', () {
      final state = _state(
        chunks: [
          _chunk('closed', {'group'}),
        ],
        catchUpChunks: {'closed'},
      );

      expect(
        planNextRefresh(state, Random(1))?.mode,
        RefreshMode.normal,
        reason: 'The group was closed, so it is refreshed at the normal rhythm',
      );
    });

    test('Should list the late chunks of the feeds a catch-up is for', () {
      final chunks = [
        _chunk('late', {'-1'}),
        _chunk('fresh', {'-1'}),
        _chunk('elsewhere', {'group'}),
      ];
      final times = {'fresh': _refreshedAgo(const Duration(minutes: 1))};

      expect(lateChunksOf(chunks, times, {'-1'}, _now), {
        'late',
      }, reason: 'The catch-up targets the late chunks of its feeds only');
    });
  });

  group('F25: past 15 catch-up requests, the chunks wait for the normal rhythm', () {
    test('Should plan at the normal rhythm once the catch-up budget is spent', () {
      final budget = CatchUpBudget();
      const accountEndpoint = AccountEndpoint(account: 'alice', endpoint: _search);
      for (var i = 0; i < catchUpRequestsPerWindow; i++) {
        budget.spend(accountEndpoint, null, _now);
      }
      final state = _state(
        chunks: [
          _chunk('late', {'-1'}),
        ],
        catchUpChunks: {'late'},
        budget: budget,
      );

      expect(planNextRefresh(state, Random(1))?.mode, RefreshMode.normal, reason: 'The catch-up budget is spent');
    });
  });

  group('F33: the background refresh takes the account that can send first, then the one with most credits', () {
    test('Should take the account that can send first', () {
      final regulator = RequestRegulator(Random(3));
      regulator.reserve(const AccountEndpoint(account: 'alice', endpoint: _search), RequestOrigin.user, _now);
      final state = _state(
        chunks: [
          _chunk('late', {'-1'}),
        ],
        accounts: [_alice, _bob],
        regulator: regulator,
      );

      expect(planNextRefresh(state, Random(1))?.account, _bob, reason: 'Alice just sent a search');
    });

    test('Should take the account with the most credits when both can send now', () {
      final status = AccountEndpointStatus();
      final resetAt = _now.add(const Duration(minutes: 10));
      status.record(
        const AccountEndpoint(account: 'alice', endpoint: _search),
        _answer(200, remaining: 20, resetAt: resetAt, sentAt: _now),
        sent: 1,
        now: _now,
        loginId: _alice.id,
      );
      status.record(
        const AccountEndpoint(account: 'bob', endpoint: _search),
        _answer(200, remaining: 40, resetAt: resetAt, sentAt: _now),
        sent: 2,
        now: _now,
        loginId: _bob.id,
      );
      final state = _state(
        chunks: [
          _chunk('late', {'-1'}),
        ],
        catchUpChunks: {'late'},
        accounts: [_alice, _bob],
        status: status,
      );

      expect(planNextRefresh(state, Random(1))?.account, _bob, reason: 'Bob has more credits left');
    });
  });

  group('F8: a request of the user goes before the background refresh', () {
    test('Should plan the background request after a request of the user just reserved', () {
      final regulator = RequestRegulator(Random(4));
      final userStart = regulator.reserve(
        const AccountEndpoint(account: 'alice', endpoint: '/UserTweets'),
        RequestOrigin.user,
        _now,
      );
      final state = _state(
        chunks: [
          _chunk('late', {'-1'}),
        ],
        catchUpChunks: {'late'},
        regulator: regulator,
      );

      expect(
        planNextRefresh(state, Random(1))!.start.isAfter(userStart),
        isTrue,
        reason: 'The next page the user asked for leaves first',
      );
    });
  });

  group('F64: an endpoint every account was refused for is no longer asked for', () {
    test('Should plan nothing for a chunk all accounts were refused for', () {
      final status = AccountEndpointStatus()
        ..record(
          const AccountEndpoint(account: 'alice', endpoint: _search),
          _answer(403, remaining: 40, resetAt: _now.add(const Duration(minutes: 10)), sentAt: _now),
          sent: 1,
          now: _now,
          loginId: _alice.id,
        );

      expect(
        planNextRefresh(
          _state(
            chunks: [
              _chunk('late', {'-1'}),
            ],
            status: status,
          ),
          Random(1),
        ),
        isNull,
        reason: 'X forbids the search to the only account',
      );
    });
  });

  group('F24, F25, F28, F29: over 20 minutes, a feed of 50 chunks with one account', () {
    test('Should catch up 15 chunks at the minimal gap, then go at the normal rhythm within the quota', () {
      final chunks = List.generate(50, (i) => _chunk('c$i', {'-1'}));
      final times = <String, RefreshTimes>{};
      final target = chunks.map((chunk) => chunk.hash).toSet();
      final status = AccountEndpointStatus();
      final regulator = RequestRegulator(Random(5));
      final budget = CatchUpBudget();
      final windowEnd = _now.add(const Duration(minutes: 15));
      const accountEndpoint = AccountEndpoint(account: 'alice', endpoint: _search);
      final sent = <({DateTime at, RefreshMode mode, int remaining})>[];
      var now = _now;
      var remaining = 50;

      while (true) {
        final state = _state(
          chunks: chunks,
          times: times,
          catchUpChunks: target,
          status: status,
          regulator: regulator,
          budget: budget,
          now: now,
        );
        final plan = planNextRefresh(state, Random(6));
        if (plan == null || plan.start.isAfter(_now.add(const Duration(minutes: 20)))) break;
        now = plan.start;
        regulator.reserve(accountEndpoint, RequestOrigin.background, now);
        final limit = status.limitOf(accountEndpoint, now);
        if (plan.mode == RefreshMode.catchUp) budget.spend(accountEndpoint, limit, now);
        status.consume(accountEndpoint, now);
        remaining = now.isBefore(windowEnd) ? remaining - 1 : 49;
        final resetAt = now.isBefore(windowEnd) ? windowEnd : windowEnd.add(const Duration(minutes: 15));
        sent.add((at: now, mode: plan.mode, remaining: remaining));
        status.record(
          accountEndpoint,
          _answer(200, remaining: remaining, resetAt: resetAt, sentAt: now),
          sent: sent.length,
          now: now,
          loginId: _alice.id,
        );
        times[plan.chunk.hash] = (refreshedAt: now, attemptedAt: now);
        target.remove(plan.chunk.hash);
      }

      final firstWindow = sent.where((request) => request.at.isBefore(windowEnd)).toList();
      final catchUp = firstWindow.where((request) => request.mode == RefreshMode.catchUp).toList();
      final gaps = [for (var i = 1; i < firstWindow.length; i++) firstWindow[i].at.difference(firstWindow[i - 1].at)];
      expect(catchUp, hasLength(catchUpRequestsPerWindow), reason: 'F25: 15 catch-up requests over the window');
      expect(
        gaps.take(catchUp.length - 1),
        everyElement(lessThanOrEqualTo(const Duration(seconds: 10))),
        reason: 'F24: the catch-up goes at the minimal gap',
      );
      expect(
        gaps.skip(catchUp.length),
        everyElement(greaterThanOrEqualTo(normalRhythmFloor)),
        reason: 'F28: then the normal rhythm of 29 s at least',
      );
      expect(
        firstWindow.last.remaining,
        greaterThanOrEqualTo(reservedCredits),
        reason: 'F29: the last 10 credits of the window stay with the user',
      );
      expect(
        sent.skip(firstWindow.length).where((request) => request.mode == RefreshMode.catchUp),
        isNotEmpty,
        reason: 'F25: a new window gives the catch-up a new budget',
      );
    });
  });
}
