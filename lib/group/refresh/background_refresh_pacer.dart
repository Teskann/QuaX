import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/request_regulator.dart';

/// The shortest wait between two background requests of an account: X suspends accounts that search much more often.
const normalRhythmFloor = Duration(minutes: 1);

/// Credits of each window the loop leaves to the user.
const reservedCredits = 10;

/// Whether the background refresh may spend a credit of [limit], an unknown quota counting as enough.
bool backgroundMayUseCredit(RateLimit? limit) => limit == null || limit.remaining > reservedCredits;

/// When the background refresh may send its next request of an account: the credits left, reserve aside, spread over
/// the rest of the quota window, never faster than every [interval], or at the end of the window once only the reserve
/// is left.
DateTime normalRhythmStart({
  required LastFeedSearch? last,
  required RateLimit? limit,
  required Duration interval,
  required DateTime now,
}) {
  assert(interval >= normalRhythmFloor);
  if (!backgroundMayUseCredit(limit)) {
    final afterInterval = last?.start.add(interval + last.jitter) ?? now;
    return afterInterval.isAfter(limit!.resetAt) ? afterInterval : limit.resetAt;
  }
  if (last == null) return now;
  final creditSpacing = limit == null
      ? Duration.zero
      : limit.resetAt.difference(last.start) ~/ (limit.remaining - reservedCredits);
  final gap = creditSpacing > interval ? creditSpacing : interval;
  return last.start.add(gap + last.jitter);
}
