import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/request_regulator.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12);
  const search = AccountEndpoint(account: 'alice', endpoint: '/SearchTimeline');
  const profile = AccountEndpoint(account: 'alice', endpoint: '/UserByScreenName');
  const otherAccountSearch = AccountEndpoint(account: 'bob', endpoint: '/SearchTimeline');
  const user = RequestOrigin.user;
  const background = RequestOrigin.background;

  Duration gap(DateTime from, DateTime to) => to.difference(from);
  Matcher between(Duration low, Duration high) => allOf(greaterThanOrEqualTo(low), lessThanOrEqualTo(high));

  group('F3: two requests of the same type of an account are always spaced', () {
    test('Should space two requests of the user on the same endpoint by 2 to 10 s', () {
      final regulator = RequestRegulator(Random(1));
      final first = regulator.reserve(search, user, now);
      final second = regulator.reserve(search, user, now);

      expect(first, now, reason: 'Nothing was sent before, so the first request should leave at once');
      expect(
        gap(first, second),
        between(const Duration(seconds: 2), const Duration(seconds: 10)),
        reason:
            'Two searches of the same account should be spaced by the minimal gap, even when reserved at the '
            'same moment',
      );
    });

    test('Should space a background request from a request of the user on the same endpoint', () {
      final regulator = RequestRegulator(Random(2));
      final first = regulator.reserve(search, background, now);
      final second = regulator.reserve(search, user, now);

      expect(
        gap(first, second),
        greaterThanOrEqualTo(const Duration(seconds: 2)),
        reason: 'The minimal gap holds whatever the origin of the requests',
      );
    });

    test('Should not space requests of other endpoints or other accounts', () {
      final regulator = RequestRegulator(Random(3));
      regulator.reserve(search, user, now);

      expect(
        regulator.reserve(profile, user, now),
        now,
        reason: 'X counts each endpoint apart, so a profile should open at once after a search',
      );
      expect(
        regulator.reserve(otherAccountSearch, user, now),
        now,
        reason: 'Another account has its own pace, so its search should leave at once',
      );
    });

    test('Should draw a gap once and keep it when asked again', () {
      final regulator = RequestRegulator(Random(4));
      regulator.reserve(search, user, now);
      final asked = List.generate(5, (_) => regulator.earliestStart(search, user, now));

      expect(
        asked.toSet(),
        hasLength(1),
        reason: 'Drawing again at each question would bring the gap closer to its floor',
      );
    });
  });

  group('F5: a request of the user leaves at once, unless the background refresh just sent one', () {
    test('Should leave at once when nothing was sent before', () {
      expect(
        RequestRegulator(Random(6)).reserve(search, user, now),
        now,
        reason: 'The user should never wait for no reason',
      );
    });

    test('Should wait 0.5 to 2 s after a background request of the same account', () {
      final regulator = RequestRegulator(Random(7));
      final loop = regulator.reserve(search, background, now);
      final opened = regulator.reserve(profile, user, now);

      expect(
        gap(loop, opened),
        between(const Duration(milliseconds: 500), const Duration(seconds: 2)),
        reason: 'A person does not open a profile in the same instant as the feed refreshes',
      );
    });

    test('Should send the requests of one gesture together', () {
      final regulator = RequestRegulator(Random(8));
      regulator.reserve(search, background, now);
      final profileStart = regulator.reserve(profile, user, now);
      final tweetsStart = regulator.reserve(
        const AccountEndpoint(account: 'alice', endpoint: '/UserTweets'),
        user,
        now,
      );

      expect(
        tweetsStart,
        profileStart,
        reason:
            'F6: the website loads a profile and its posts at the same time, so the gap after a background '
            'request is drawn once for all the requests of the user',
      );
    });
  });

  group('F7: each request of the user pushes back the next background request', () {
    test('Should hold the next background request by the minimal gap', () {
      final regulator = RequestRegulator(Random(9));
      final opened = regulator.reserve(profile, user, now);
      final loop = regulator.earliestStart(search, background, now);

      expect(
        gap(opened, loop),
        between(const Duration(seconds: 2), const Duration(seconds: 10)),
        reason: 'The background refresh waits for the user to finish browsing',
      );
    });

    test('Should hold it after the latest request of the user', () {
      final regulator = RequestRegulator(Random(10));
      regulator.reserve(profile, user, now);
      final later = now.add(const Duration(seconds: 30));
      final opened = regulator.reserve(profile, user, later);

      expect(
        gap(opened, regulator.earliestStart(search, background, later)),
        greaterThan(Duration.zero),
        reason: 'Every request of the user pushes the background refresh back, not only the first one',
      );
    });

    test('Should never bring the next background request forward', () {
      for (var seed = 0; seed < 20; seed++) {
        final regulator = RequestRegulator(Random(seed));
        regulator.reserve(profile, user, now);
        final held = regulator.earliestStart(search, background, now);
        regulator.reserve(const AccountEndpoint(account: 'alice', endpoint: '/UserTweets'), user, now);

        expect(
          gap(held, regulator.earliestStart(search, background, now)),
          greaterThanOrEqualTo(Duration.zero),
          reason: 'A shorter gap drawn for a later request of the user should not cut the wait of the first one',
        );
      }
    });
  });

  group('F4: two background requests of an account are always spaced', () {
    test('Should space two background requests of an account on different endpoints by 2 to 10 s', () {
      final regulator = RequestRegulator(Random(11));
      final first = regulator.reserve(search, background, now);
      final second = regulator.reserve(profile, background, now);

      expect(
        gap(first, second),
        between(const Duration(seconds: 2), const Duration(seconds: 10)),
        reason: 'The background refresh never sends two requests of an account together, whatever their type',
      );
    });
  });

  group('F28: the normal rhythm of the loop', () {
    test('Should draw the jitter of the normal rhythm once, when the background request is reserved', () {
      final regulator = RequestRegulator(Random(12));
      final start = regulator.reserve(search, background, now);
      final asked = List.generate(5, (_) => regulator.lastFeedSearch('alice'));

      expect(asked.toSet(), hasLength(1), reason: 'Drawing again at each question would bring the gap to its floor');
      expect(asked.first?.start, start, reason: 'The normal rhythm counts from the last background request');
    });
  });
}
