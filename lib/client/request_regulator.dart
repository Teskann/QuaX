import 'dart:math';

import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/utils/random_delay.dart';

enum RequestOrigin {
  user,

  /// A search to refresh a feed the user waits for: it leaves like a request of the user, and takes the turn of the
  /// background refresh.
  gesture,
  background,
}

const sameEndpointGap = RandomDelay(
  floor: Duration(seconds: 2),
  median: Duration(seconds: 1),
  cap: Duration(seconds: 10),
);

/// Extra wait drawn for each background request, added by the pacer.
const normalRhythmJitter = RandomDelay(floor: Duration.zero, median: Duration(seconds: 1));

const userAfterBackgroundGap = RandomDelay(
  floor: Duration(milliseconds: 500),
  median: Duration(milliseconds: 500),
  cap: Duration(seconds: 2),
);

/// Gives the time when each request of an account may leave.
class RequestRegulator {
  final Random _random;
  final RandomDelay _sameEndpointGap;
  final RandomDelay _userAfterBackgroundGap;
  final RandomDelay _normalRhythmJitter;

  final Map<AccountEndpoint, DateTime> _endpointOpensAt = {};
  final Map<String, DateTime> _userOpensAt = {};
  final Map<String, DateTime> _backgroundOpensAt = {};
  final Map<String, LastFeedSearch> _lastFeedSearch = {};

  RequestRegulator(
    this._random, {
    this._sameEndpointGap = sameEndpointGap,
    this._userAfterBackgroundGap = userAfterBackgroundGap,
    this._normalRhythmJitter = normalRhythmJitter,
  });

  RequestRegulator.unthrottled()
    : this(
        Random(),
        sameEndpointGap: RandomDelay.none,
        userAfterBackgroundGap: RandomDelay.none,
        normalRhythmJitter: RandomDelay.none,
      );

  /// The last search to refresh a feed reserved for [account], if any.
  LastFeedSearch? lastFeedSearch(String account) => _lastFeedSearch[account];

  DateTime earliestStart(AccountEndpoint accountEndpoint, RequestOrigin origin, DateTime now) {
    final originOpensAt = switch (origin) {
      RequestOrigin.user || RequestOrigin.gesture => _userOpensAt[accountEndpoint.account],
      RequestOrigin.background => _backgroundOpensAt[accountEndpoint.account],
    };
    return [now, _endpointOpensAt[accountEndpoint], originOpensAt].nonNulls.reduce(_latest);
  }

  DateTime reserve(AccountEndpoint accountEndpoint, RequestOrigin origin, DateTime now) {
    final start = earliestStart(accountEndpoint, origin, now);
    final account = accountEndpoint.account;
    // Each gap is drawn once, here, and kept
    _endpointOpensAt[accountEndpoint] = start.add(_sameEndpointGap.draw(_random));
    // Any request of the account holds its next background request
    _holdBackground(account, start.add(_sameEndpointGap.draw(_random)));
    if (origin != RequestOrigin.user) {
      _userOpensAt[account] = start.add(_userAfterBackgroundGap.draw(_random));
      _lastFeedSearch[account] = (start: start, jitter: _normalRhythmJitter.draw(_random));
    }
    return start;
  }

  void _holdBackground(String account, DateTime time) =>
      _backgroundOpensAt[account] = _latest(_backgroundOpensAt[account] ?? time, time);
}

DateTime _latest(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

/// When the last search of an account to refresh a feed left, and the jitter drawn for the wait after it.
typedef LastFeedSearch = ({DateTime start, Duration jitter});
