import 'dart:io' show HttpDate;
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_cache.dart';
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
  String? shownFeed = '-1',
  List<Account>? accounts,
  AccountEndpointStatus? status,
  RequestRegulator? regulator,
  DateTime? now,
}) => RefreshState(
  chunks: chunks,
  times: times,
  chunksInFlight: chunksInFlight,
  shownFeed: shownFeed,
  accounts: accounts ?? [_alice],
  endpointStatus: status ?? AccountEndpointStatus(),
  regulator: regulator ?? RequestRegulator.unthrottled(),
  interval: normalRhythmFloor,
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

    test('Should refresh only the chunks of the shown feed', () {
      final state = _state(
        chunks: [_chunk('other', {'group'})],
        times: {'other': _refreshedAgo(const Duration(hours: 2))},
      );

      expect(plannedHash(state), isNull, reason: 'A feed the user does not read is not searched');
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

  group('A chunk has one request at a time', () {
    test('Should not plan for a chunk in flight', () {
      final state = _state(
        chunks: [
          _chunk('busy', {'-1'}),
          _chunk('free', {'-1'}),
        ],
        chunksInFlight: {'busy'},
      );

      final plan = planNextRefresh(state, Random(1));

      expect(plan?.chunk.hash, 'free', reason: 'A chunk is never asked for twice at the same time');
    });
  });

  group('A feed of one chunk needs no loop', () {
    test('Should plan nothing for a feed of one chunk, even late', () {
      final state = _state(
        chunks: [
          _chunk('only', {'-1'}),
          _chunk('other', {'group'}),
        ],
        times: {'only': _refreshedAgo(const Duration(hours: 1))},
      );

      expect(planNextRefresh(state, Random(1)), isNull, reason: 'A pull refreshes all of the feed');
    });
  });

  group('F33: the background refresh takes the account that can send first, then the one with most credits', () {
    test('Should take the account that can send first', () {
      final regulator = RequestRegulator(Random(3));
      regulator.reserve(const AccountEndpoint(account: 'alice', endpoint: _search), RequestOrigin.user, _now);
      final state = _state(
        chunks: [
          _chunk('late', {'-1'}),
          _chunk('other', {'-1'}),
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
          _chunk('other', {'-1'}),
        ],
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
          _chunk('other', {'-1'}),
        ],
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
              _chunk('other', {'-1'}),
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

  group('Over 15 minutes, a feed of 50 chunks never loaded with one account', () {
    test('Should send at most 15 searches, a minute apart at least', () {
      final chunks = List.generate(50, (i) => _chunk('c$i', {'-1'}));
      final times = <String, RefreshTimes>{};
      final regulator = RequestRegulator(Random(5));
      const accountEndpoint = AccountEndpoint(account: 'alice', endpoint: _search);
      final sent = <DateTime>[];
      var now = _now;

      while (true) {
        final plan = planNextRefresh(_state(chunks: chunks, times: times, regulator: regulator, now: now), Random(6));
        if (plan == null || !plan.start.isBefore(_now.add(const Duration(minutes: 15)))) break;
        now = plan.start;
        regulator.reserve(accountEndpoint, RequestOrigin.background, now);
        sent.add(now);
        times[plan.chunk.hash] = (refreshedAt: now, attemptedAt: now);
      }

      final gaps = [for (var i = 1; i < sent.length; i++) sent[i].difference(sent[i - 1])];
      expect(sent.length, lessThanOrEqualTo(15), reason: 'X suspends accounts that search much more often');
      expect(gaps, everyElement(greaterThanOrEqualTo(normalRhythmFloor)), reason: 'No burst, even with a cold cache');
    });
  });
}
