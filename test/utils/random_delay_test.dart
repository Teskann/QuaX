import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/utils/random_delay.dart';

void main() {
  List<Duration> drawMany(RandomDelay delay) {
    final random = Random(42);
    return List.generate(20000, (_) => delay.draw(random))..sort();
  }

  Duration percentile(List<Duration> sorted, double rank) => sorted[(sorted.length * rank).floor()];

  group('F1: no delay is fixed', () {
    test('Should never draw a delay below its floor', () {
      final delays = drawMany(sameEndpointGap);

      expect(
        delays.first,
        greaterThanOrEqualTo(const Duration(seconds: 2)),
        reason: 'The floor of the gap between two requests of the same type is 2 s',
      );
    });

    test('Should never draw a delay above its cap', () {
      final delays = drawMany(sameEndpointGap);

      expect(
        delays.last,
        const Duration(seconds: 10),
        reason:
            'The gap between two requests of the same type is capped at 10 s in all, and the rare long '
            'extras of the log-normal law should reach that cap',
      );
    });

    test('Should add an extra of about 1 s, under 3 s nine times out of ten', () {
      final extras = drawMany(sameEndpointGap).map((delay) => delay - const Duration(seconds: 2)).toList();

      expect(
        percentile(extras, 0.5).inMilliseconds,
        closeTo(1000, 50),
        reason: 'The typical extra of the gap between two requests of the same type is about 1 s',
      );
      expect(
        percentile(extras, 0.9).inMilliseconds,
        closeTo(3000, 150),
        reason: 'Nine extras out of ten should stay under about 3 s, with a longer one now and then',
      );
    });

    test('Should vary from one draw to the next', () {
      final delays = drawMany(userAfterBackgroundGap);

      expect(
        delays.toSet().length,
        greaterThan(1000),
        reason: 'A fixed delay would make the requests look like a machine to X',
      );
      expect(
        delays.first,
        greaterThanOrEqualTo(const Duration(milliseconds: 500)),
        reason: 'The gap between a background request and a request of the user has a floor of 0.5 s',
      );
      expect(
        delays.last,
        lessThanOrEqualTo(const Duration(seconds: 2)),
        reason: 'The gap between a background request and a request of the user is capped at 2 s',
      );
    });
  });
}
