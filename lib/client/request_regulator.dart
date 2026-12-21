import 'dart:math';

import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/utils/random_delay.dart';

enum RequestOrigin { user, background }

const sameEndpointGap = RandomDelay(
  floor: Duration(seconds: 2),
  median: Duration(seconds: 1),
  cap: Duration(seconds: 10),
);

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

  final Map<AccountEndpoint, DateTime> _endpointOpensAt = {};
  final Map<String, DateTime> _userOpensAt = {};
  final Map<String, DateTime> _backgroundOpensAt = {};

  RequestRegulator(
    this._random, {
    this._sameEndpointGap = sameEndpointGap,
    this._userAfterBackgroundGap = userAfterBackgroundGap,
  });

  RequestRegulator.unthrottled()
    : this(Random(), sameEndpointGap: RandomDelay.none, userAfterBackgroundGap: RandomDelay.none);

  DateTime earliestStart(AccountEndpoint accountEndpoint, RequestOrigin origin, DateTime now) {
    final originOpensAt = switch (origin) {
      RequestOrigin.user => _userOpensAt[accountEndpoint.account],
      RequestOrigin.background => _backgroundOpensAt[accountEndpoint.account],
    };
    return [now, _endpointOpensAt[accountEndpoint], originOpensAt].nonNulls.reduce(_latest);
  }

  DateTime reserve(AccountEndpoint accountEndpoint, RequestOrigin origin, DateTime now) {
    final start = earliestStart(accountEndpoint, origin, now);
    final account = accountEndpoint.account;
    // Each gap is drawn once, here, and kept
    _endpointOpensAt[accountEndpoint] = start.add(_sameEndpointGap.draw(_random));
    switch (origin) {
      case RequestOrigin.user:
        final backgroundOpensAt = start.add(_sameEndpointGap.draw(_random));
        _backgroundOpensAt[account] = _latest(_backgroundOpensAt[account] ?? backgroundOpensAt, backgroundOpensAt);
      case RequestOrigin.background:
        _userOpensAt[account] = start.add(_userAfterBackgroundGap.draw(_random));
    }
    return start;
  }
}

DateTime _latest(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
