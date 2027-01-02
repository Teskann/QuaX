import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';

void main() {
  final now = DateTime(2026, 12, 21, 12);
  RateLimit limit(int remaining, Duration resetIn) => RateLimit(remaining, now.add(resetIn));
  final last = (start: now, jitter: const Duration(milliseconds: 700));

  group('F28: each account keeps the normal rhythm of the loop', () {
    test('Should wait a minute plus the extra drawn after the last background request', () {
      expect(
        normalRhythmStart(last: last, limit: null, interval: normalRhythmFloor, now: now),
        now.add(const Duration(minutes: 1, milliseconds: 700)),
        reason: 'With an unknown quota, the loop goes at its normal rhythm',
      );
    });

    test('Should send at once when the account sent nothing in the background yet', () {
      expect(
        normalRhythmStart(last: null, limit: null, interval: normalRhythmFloor, now: now),
        now,
        reason: 'There is nothing to wait for',
      );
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
        normalRhythmStart(last: last, limit: spent, interval: normalRhythmFloor, now: now),
        spent.resetAt,
        reason: 'X gives a full quota at the end of the window',
      );
    });

    test('Should still wait for the interval when the window ends before it', () {
      expect(
        normalRhythmStart(
          last: last,
          limit: limit(10, const Duration(minutes: 5)),
          interval: const Duration(minutes: 15),
          now: now,
        ),
        now.add(const Duration(minutes: 15, milliseconds: 700)),
        reason: 'A new quota does not make the loop faster than the user asked',
      );
    });
  });

  group('F30: the loop spreads the credits left over the rest of the window', () {
    test('Should send every 15 minutes with 2 credits to use over 30 minutes', () {
      final start = normalRhythmStart(
        last: last,
        limit: limit(12, const Duration(minutes: 30)),
        interval: normalRhythmFloor,
        now: now,
      );

      expect(
        start,
        now.add(const Duration(minutes: 15, milliseconds: 700)),
        reason: '12 credits minus the 10 kept leave 2, one every 15 minutes until the end of the window',
      );
    });

    test('Should never go faster than the normal rhythm', () {
      final start = normalRhythmStart(
        last: last,
        limit: limit(50, const Duration(minutes: 15)),
        interval: normalRhythmFloor,
        now: now,
      );

      expect(
        start,
        now.add(const Duration(minutes: 1, milliseconds: 700)),
        reason: 'Many credits left do not make the loop send faster than every minute',
      );
    });
    test('Should spread the credits from the last background request', () {
      final earlier = (start: now.subtract(const Duration(seconds: 30)), jitter: Duration.zero);

      final start = normalRhythmStart(
        last: earlier,
        limit: limit(12, const Duration(minutes: 30)),
        interval: normalRhythmFloor,
        now: now,
      );

      expect(
        start,
        earlier.start.add(const Duration(minutes: 15, seconds: 15)),
        reason: 'The 2 credits share the 30 minutes 30 s left since the last request, whenever it is planned',
      );
    });
  });
}
