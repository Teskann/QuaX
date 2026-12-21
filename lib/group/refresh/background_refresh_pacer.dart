import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/request_regulator.dart';

/// The shortest wait between two background requests of an account.
const normalRhythmFloor = Duration(seconds: 29);

/// Credits of each window the loop leaves to the user.
const reservedCredits = 10;

/// The most catch-up requests of an account on an endpoint over a quota window.
const catchUpRequestsPerWindow = 15;

/// The quota window assumed until X tells its end.
const provisionalWindow = Duration(minutes: 15);

/// Whether the background refresh may spend a credit of [limit], an unknown quota counting as enough.
bool backgroundMayUseCredit(RateLimit? limit) => limit == null || limit.remaining > reservedCredits;

/// When the background refresh may send a catch-up request: at once, or at the end of the window once only the
/// reserve is left.
DateTime catchUpStart(RateLimit? limit, DateTime now) => backgroundMayUseCredit(limit) ? now : limit!.resetAt;

/// When the background refresh may send its next request of an account at the normal rhythm: the credits left,
/// reserve aside, spread over the rest of the quota window, never faster than [normalRhythmFloor].
DateTime normalRhythmStart({required LastBackgroundRequest? last, required RateLimit? limit, required DateTime now}) {
  if (!backgroundMayUseCredit(limit) || last == null) return catchUpStart(limit, now);
  final creditSpacing = limit == null
      ? Duration.zero
      : limit.resetAt.difference(last.start) ~/ (limit.remaining - reservedCredits);
  final gap = creditSpacing > normalRhythmFloor ? creditSpacing : normalRhythmFloor;
  return last.start.add(gap + last.jitter);
}

/// Counts the catch-up requests of the background refresh for each account and endpoint, over a quota window.
class CatchUpBudget {
  final Map<AccountEndpoint, _CatchUpWindow> _windows = {};

  bool hasRoom(AccountEndpoint accountEndpoint, RateLimit? limit, DateTime now) =>
      _current(accountEndpoint, limit, now).spent < catchUpRequestsPerWindow;

  void spend(AccountEndpoint accountEndpoint, RateLimit? limit, DateTime now) {
    final current = _current(accountEndpoint, limit, now);
    _windows[accountEndpoint] = (spent: current.spent + 1, windowEnd: current.windowEnd);
  }

  _CatchUpWindow _current(AccountEndpoint accountEndpoint, RateLimit? limit, DateTime now) {
    final known = _windows[accountEndpoint];
    if (known == null || !known.windowEnd.isAfter(now)) {
      return (spent: 0, windowEnd: limit?.resetAt ?? now.add(provisionalWindow));
    }
    return (spent: known.spent, windowEnd: limit?.resetAt ?? known.windowEnd);
  }
}

typedef _CatchUpWindow = ({int spent, DateTime windowEnd});
