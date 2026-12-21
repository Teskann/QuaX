import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12);
  const search = AccountEndpoint(account: 'alice', endpoint: '/SearchTimeline');
  RateLimit limit(int remaining, Duration resetIn) => RateLimit(remaining, now.add(resetIn));
  final last = (start: now, jitter: const Duration(milliseconds: 700));

  group('F28: each account keeps the normal rhythm of the loop', () {
    test('Should wait 29 s plus the extra drawn after the last background request', () {
      expect(
        normalRhythmStart(last: last, limit: null, now: now),
        now.add(const Duration(seconds: 29, milliseconds: 700)),
        reason: 'With an unknown quota, the loop goes at its normal rhythm',
      );
    });

    test('Should send at once when the account sent nothing in the background yet', () {
      expect(normalRhythmStart(last: null, limit: null, now: now), now, reason: 'There is nothing to wait for');
    });
  });

  group('F29: the loop never uses the last 10 credits of a window', () {
    test('Should keep 10 credits for the user', () {
      expect(
        backgroundMayUseCredit(limit(10, const Duration(minutes: 5))),
        isFalse,
        reason: 'The user may still need these requests',
      );
      expect(
        backgroundMayUseCredit(limit(11, const Duration(minutes: 5))),
        isTrue,
        reason: 'One credit is above the reserve',
      );
      expect(backgroundMayUseCredit(null), isTrue, reason: 'An unknown quota counts as enough');
    });

    test('Should wait for the end of the window once only the reserve is left', () {
      final spent = limit(10, const Duration(minutes: 5));

      expect(
        normalRhythmStart(last: last, limit: spent, now: now),
        spent.resetAt,
        reason: 'X gives a full quota at the end of the window',
      );
    });
  });

  group('F30: the loop spreads the credits left over the rest of the window', () {
    test('Should send once a minute with 6 credits to use over 6 minutes', () {
      final start = normalRhythmStart(last: last, limit: limit(16, const Duration(minutes: 6)), now: now);

      expect(
        start,
        now.add(const Duration(minutes: 1, milliseconds: 700)),
        reason: '16 credits minus the 10 kept leave 6, one per minute until the end of the window',
      );
    });

    test('Should never go faster than the normal rhythm', () {
      final start = normalRhythmStart(last: last, limit: limit(50, const Duration(minutes: 15)), now: now);

      expect(
        start,
        now.add(const Duration(seconds: 29, milliseconds: 700)),
        reason: 'Many credits left do not make the loop send faster than every 29 s',
      );
    });
    test('Should spread the credits from the last background request', () {
      final earlier = (start: now.subtract(const Duration(seconds: 30)), jitter: Duration.zero);

      final start = normalRhythmStart(last: earlier, limit: limit(16, const Duration(minutes: 6)), now: now);

      expect(
        start,
        earlier.start.add(const Duration(seconds: 65)),
        reason: 'The 6 credits share the 6 minutes 30 s left since the last request, whenever it is planned',
      );
    });
  });

  group('F25: the catch-up sends at most 15 requests per account and type over a window', () {
    test('Should allow 15 catch-up requests, then stop', () {
      final budget = CatchUpBudget();
      final window = limit(40, const Duration(minutes: 15));
      for (var i = 0; i < 15; i++) {
        expect(budget.hasRoom(search, window, now), isTrue, reason: 'Request ${i + 1} is within the budget');
        budget.spend(search, window, now);
      }

      expect(budget.hasRoom(search, window, now), isFalse, reason: 'The 16th waits for the normal rhythm');
    });

    test('Should count the requests of other endpoints apart', () {
      final budget = CatchUpBudget();
      for (var i = 0; i < 15; i++) {
        budget.spend(search, null, now);
      }

      expect(
        budget.hasRoom(const AccountEndpoint(account: 'alice', endpoint: '/CommunityTweetsTimeline'), null, now),
        isTrue,
        reason: 'X counts each type of request on its own',
      );
    });

    test('Should start a new budget with the next window of X', () {
      final budget = CatchUpBudget();
      final window = limit(40, const Duration(minutes: 5));
      for (var i = 0; i < 15; i++) {
        budget.spend(search, window, now);
      }
      final nextWindow = now.add(const Duration(minutes: 6));

      expect(
        budget.hasRoom(search, null, nextWindow),
        isTrue,
        reason: 'X said its window ends after 5 minutes, sooner than the provisional 15',
      );
    });

    test('Should assume a window of 15 minutes from the first request until X tells its end', () {
      final budget = CatchUpBudget();
      for (var i = 0; i < 15; i++) {
        budget.spend(search, null, now);
      }

      expect(
        budget.hasRoom(search, null, now.add(const Duration(minutes: 14))),
        isFalse,
        reason: 'The provisional window is not over yet',
      );
      expect(
        budget.hasRoom(search, null, now.add(const Duration(minutes: 15))),
        isTrue,
        reason: 'The provisional window ends 15 minutes after the first request',
      );
    });

    test('Should take the end of the window X tells over the provisional one', () {
      final budget = CatchUpBudget();
      budget.spend(search, null, now);
      final window = limit(40, const Duration(minutes: 5));
      for (var i = 0; i < 14; i++) {
        budget.spend(search, window, now);
      }

      expect(
        budget.hasRoom(search, null, now.add(const Duration(minutes: 6))),
        isTrue,
        reason: 'X said its window ends after 5 minutes, so the provisional 15 minutes no longer hold',
      );
    });
  });
}
