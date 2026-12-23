import 'dart:io' show HttpDate;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/database/entities.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12);
  const search = AccountEndpoint(account: 'alice', endpoint: '/SearchTimeline');
  const tweetDetail = AccountEndpoint(account: 'alice', endpoint: '/TweetDetail');

  int epochSeconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

  /// An answer of X sent at [sentAt] on its own clock, whose window ends at [resetAt].
  http.Response answer(int statusCode, {int? remaining, DateTime? resetAt, DateTime? sentAt}) => http.Response(
    '{}',
    statusCode,
    headers: {
      'date': HttpDate.format(sentAt ?? now),
      if (remaining != null) 'x-rate-limit-remaining': '$remaining',
      if (resetAt != null) 'x-rate-limit-reset': '${epochSeconds(resetAt)}',
    },
  );

  final resetAt = now.add(const Duration(minutes: 15));

  group('F27: X gives a quota per account, per type of request and per window', () {
    test('Should read the quota and the end of the window from the headers', () {
      final limit = RateLimit.fromHeaders({
        'x-rate-limit-remaining': '47',
        'x-rate-limit-reset': '${epochSeconds(resetAt)}',
        'date': HttpDate.format(now),
      }, now);

      expect(limit?.remaining, 47, reason: 'x-rate-limit-remaining is the number of requests left in the window');
      expect(limit?.resetAt, resetAt, reason: 'x-rate-limit-reset is in epoch seconds');
    });

    test('Should read the end of the window relative to the date of the answer', () {
      final phoneAhead = now.add(const Duration(hours: 2));
      final limit = RateLimit.fromHeaders({
        'x-rate-limit-remaining': '47',
        'x-rate-limit-reset': '${epochSeconds(resetAt)}',
        'date': HttpDate.format(now),
      }, phoneAhead);

      expect(
        limit?.resetAt,
        phoneAhead.add(const Duration(minutes: 15)),
        reason: 'X said the window ends 15 minutes after its answer, which holds whatever the clock of the phone',
      );
    });

    test('Should ignore missing or malformed headers', () {
      expect(
        RateLimit.fromHeaders({'content-type': 'application/json'}, now),
        isNull,
        reason: 'Some answers carry no quota, which should not be mistaken for an empty one',
      );
      expect(
        RateLimit.fromHeaders({'x-rate-limit-remaining': 'abc', 'x-rate-limit-reset': '1'}, now),
        isNull,
        reason: 'The API is reverse-engineered, so a malformed header should be ignored rather than throw',
      );
    });

    test('Should refuse credit once the quota is spent, until the end of the window', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(200, remaining: 0, resetAt: resetAt), sent: 1, now: now, loginId: 'csrf');

      expect(status.hasCredit(search, now), isFalse, reason: 'Another search would only get a 429');
      expect(
        status.hasCredit(search, resetAt.add(const Duration(seconds: 1))),
        isTrue,
        reason: 'X gives a full quota again after the end of the window',
      );
      expect(
        status.hasCredit(tweetDetail, now),
        isTrue,
        reason: 'X limits each endpoint on its own, so the account can still open a post',
      );
    });

    test('Should count down one credit per request sent', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(200, remaining: 2, resetAt: resetAt), sent: 1, now: now, loginId: 'csrf');
      status.consume(search, now);

      expect(status.limitOf(search, now)?.remaining, 1, reason: 'One request sent should spend one credit');

      status.consume(search, now);

      expect(
        status.hasCredit(search, now),
        isFalse,
        reason: 'Requests not answered yet should be counted, so that requests sent together stay in the quota',
      );
    });

    test('Should keep the lowest count of a window when answers come in out of order', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(200, remaining: 3, resetAt: resetAt), sent: 2, now: now, loginId: 'csrf')
        ..record(search, answer(200, remaining: 4, resetAt: resetAt), sent: 1, now: now, loginId: 'csrf');

      expect(
        status.limitOf(search, now)?.remaining,
        3,
        reason: 'Within a window the quota only goes down, so a higher count comes from an older request',
      );
    });

    test('Should ignore an answer from an older window', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(200, remaining: 1, resetAt: resetAt), sent: 2, now: now, loginId: 'csrf')
        ..record(
          search,
          answer(200, remaining: 0, resetAt: resetAt.subtract(const Duration(minutes: 15))),
          sent: 1,
          now: now,
          loginId: 'csrf',
        );

      expect(
        status.limitOf(search, now)?.remaining,
        1,
        reason: 'An answer from a window already over says nothing of the quota left',
      );
    });

    test('Should start a new window only once the known one is over', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(200, remaining: 1, resetAt: resetAt), sent: 1, now: now, loginId: 'csrf');
      final nextWindow = resetAt.add(const Duration(minutes: 15));
      status.record(search, answer(200, remaining: 0, resetAt: nextWindow), sent: 2, now: now, loginId: 'csrf');

      expect(status.limitOf(search, now)?.remaining, 1, reason: 'The known window is not over yet');

      final afterReset = resetAt.add(const Duration(seconds: 1));
      status.record(
        search,
        answer(200, remaining: 49, resetAt: nextWindow, sentAt: afterReset),
        sent: 3,
        now: afterReset,
        loginId: 'csrf',
      );

      expect(status.limitOf(search, afterReset)?.remaining, 49, reason: 'Once it is over, X opened a full quota');
    });

    test('Should spend the window on a 429', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(200, remaining: 30, resetAt: resetAt), sent: 1, now: now, loginId: 'csrf')
        ..record(search, answer(429), sent: 2, now: now, loginId: 'csrf');

      expect(status.hasCredit(search, now), isFalse, reason: 'X refused the request, whatever the count said');
      expect(status.limitOf(search, now)?.resetAt, resetAt, reason: 'The quota comes back at the end of the window');
    });

    test('Should keep the latest end of the window X gives with a 429', () {
      final later = resetAt.add(const Duration(minutes: 5));
      final status = AccountEndpointStatus()
        ..record(search, answer(200, remaining: 30, resetAt: resetAt), sent: 1, now: now, loginId: 'csrf')
        ..record(search, answer(429, remaining: 0, resetAt: later), sent: 2, now: now, loginId: 'csrf');

      expect(
        status.limitOf(search, now)?.resetAt,
        later,
        reason: 'Coming back sooner than X said would only bring another 429',
      );
    });

    test('Should wait 15 minutes after a 429 without quota headers', () {
      final status = AccountEndpointStatus()..record(search, answer(429), sent: 1, now: now, loginId: 'csrf');

      expect(
        status.limitOf(search, now)?.resetAt,
        now.add(const Duration(minutes: 15)),
        reason: 'X said nothing of its window, so the account rests for the usual 15 minutes',
      );
    });
  });

  group('F31: the quota is learned from the answers of X and not kept', () {
    test('Should know nothing of the quota before the first answer', () {
      expect(
        AccountEndpointStatus().hasCredit(search, now),
        isTrue,
        reason: 'At each launch the quota is unknown, and an unknown quota counts as available',
      );
    });
  });

  group('F60: a 401 sets the account aside on every type of request', () {
    test('Should set the account aside on every endpoint', () {
      final status = AccountEndpointStatus()..record(search, answer(401), sent: 1, now: now, loginId: 'csrf');

      expect(status.isRefused(search, loginId: 'csrf'), isTrue, reason: 'X no longer accepts the session of the account');
      expect(status.isRefused(tweetDetail, loginId: 'csrf'), isTrue, reason: 'A refused session fails on every endpoint');
    });
  });

  group('F61: a 403 sets the account aside on its type of request only', () {
    test('Should set the account aside on this endpoint only', () {
      final status = AccountEndpointStatus()..record(search, answer(403), sent: 1, now: now, loginId: 'csrf');

      expect(status.isRefused(search, loginId: 'csrf'), isTrue, reason: 'X forbids this account the search');
      expect(status.isRefused(tweetDetail, loginId: 'csrf'), isFalse, reason: 'The account can still open a post');
    });
  });

  group('F62: an account set aside comes back after a success of the same type', () {
    test('Should bring back an account forbidden on an endpoint after a later success there', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(403), sent: 1, now: now, loginId: 'csrf')
        ..record(search, answer(200), sent: 2, now: now, loginId: 'csrf');

      expect(status.isRefused(search, loginId: 'csrf'), isFalse, reason: 'X accepted a search sent after the 403');
    });

    test('Should bring back an account refused by a 401 after a later success', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(401), sent: 1, now: now, loginId: 'csrf')
        ..record(search, answer(200), sent: 2, now: now, loginId: 'csrf');

      expect(status.isRefused(tweetDetail, loginId: 'csrf'), isFalse, reason: 'X accepted the session again');
    });

    test('Should ignore a success sent before the failure', () {
      final status = AccountEndpointStatus()
        ..record(search, answer(403), sent: 2, now: now, loginId: 'csrf')
        ..record(search, answer(200), sent: 1, now: now, loginId: 'csrf');

      expect(
        status.isRefused(search, loginId: 'csrf'),
        isTrue,
        reason: 'This success left before the 403, so it says nothing of what X allows now',
      );
    });
  });

  group('F65: other errors change nothing to the rotation of the accounts', () {
    for (final code in [404, 500, 503]) {
      test('Should keep the account after a $code', () {
        final status = AccountEndpointStatus()..record(search, answer(code), sent: 1, now: now, loginId: 'csrf');

        expect(status.isRefused(search, loginId: 'csrf'), isFalse, reason: 'A $code says nothing against the account');
        expect(status.hasCredit(search, now), isTrue, reason: 'A $code spends no quota');
      });
    }
  });

  group('Identity of an account', () {
    test('Should key an account by its screen name, which outlives a new login', () {
      final before = Account(id: 'csrf1', authHeader: '{}', screenName: 'Alice');
      final after = Account(id: 'csrf2', authHeader: '{}', screenName: 'alice');

      expect(
        accountKey(before),
        accountKey(after),
        reason:
            'The id is the CSRF token, which changes at each login, so the pace and quota of the account '
            'would start over',
      );
    });
  });

  group('A deleted account loses its status', () {
    test('Should forget the quotas and the refusals of a deleted account, and only them', () {
      const bobSearch = AccountEndpoint(account: 'bob', endpoint: '/SearchTimeline');
      final status = AccountEndpointStatus()
        ..record(search, answer(200, remaining: 3, resetAt: resetAt), sent: 1, now: now, loginId: 'a')
        ..record(tweetDetail, answer(401), sent: 2, now: now, loginId: 'a')
        ..record(search, answer(403), sent: 4, now: now, loginId: 'a')
        ..record(bobSearch, answer(403, remaining: 5, resetAt: resetAt), sent: 3, now: now, loginId: 'b');

      status.forget('alice');

      expect(status.limitOf(search, now), isNull, reason: 'The quota of the deleted account is forgotten');
      expect(status.isRefused(search, loginId: 'a'), isFalse,
          reason: 'Its refusals are forgotten too, on every endpoint and on one');
      expect(status.limitOf(bobSearch, now)?.remaining, 5, reason: 'The other accounts keep their quota');
      expect(status.isRefused(bobSearch, loginId: 'b'), isTrue, reason: 'The other accounts keep their refusals');
    });
  });
}
