import 'dart:io' show HttpDate, HttpException;

import 'package:http/http.dart' as http;
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/utils/iterables.dart';

/// Names [account] by its screen name, or by its id when it has none.
String accountKey(Account account) =>
    // The id changes at each login, the screen name does not
    account.screenName?.toLowerCase() ?? account.id;

const guestKey = 'guest';

class RateLimit {
  final int remaining;

  final DateTime resetAt;

  /// The reset time sent by X, which names the window.
  final int? window;

  const RateLimit(this.remaining, this.resetAt, {this.window});

  /// Reads the quota and the end of its window from the headers of X.
  static RateLimit? fromHeaders(Map<String, String> headers, DateTime now) {
    final remaining = int.tryParse(headers['x-rate-limit-remaining'] ?? '');
    final reset = int.tryParse(headers['x-rate-limit-reset'] ?? '');
    if (remaining == null || reset == null) {
      return null;
    }
    final resetOnX = DateTime.fromMillisecondsSinceEpoch(reset * 1000);
    final sentAt = _tryParseHttpDate(headers['date']);
    // The clock of the phone can be wrong, so the end is counted from the date of X
    final resetAt = sentAt == null ? resetOnX : now.add(resetOnX.difference(sentAt));
    return RateLimit(remaining, resetAt, window: reset);
  }
}

DateTime? _tryParseHttpDate(String? date) {
  try {
    return date == null ? null : HttpDate.parse(date);
  } on FormatException {
    return null;
  } on HttpException {
    return null;
  }
}

class AccountEndpoint {
  final String account;
  final String endpoint;

  const AccountEndpoint({required this.account, required this.endpoint});

  @override
  bool operator ==(Object other) => other is AccountEndpoint && other.account == account && other.endpoint == endpoint;

  @override
  int get hashCode => Object.hash(account, endpoint);
}

/// Keeps the quota left and the accounts X refused, for each account and endpoint.
class AccountEndpointStatus {
  final Map<AccountEndpoint, RateLimit> _limits = {};
  final Map<String, _Refusal> _rejected = {};
  final Map<AccountEndpoint, _Refusal> _forbidden = {};

  RateLimit? limitOf(AccountEndpoint accountEndpoint, DateTime now) {
    final limit = _limits[accountEndpoint];
    return limit != null && limit.resetAt.isAfter(now) ? limit : null;
  }

  bool hasCredit(AccountEndpoint accountEndpoint, DateTime now) => (limitOf(accountEndpoint, now)?.remaining ?? 1) > 0;

  void consume(AccountEndpoint accountEndpoint, DateTime now) {
    final limit = limitOf(accountEndpoint, now);
    if (limit != null) {
      _limits[accountEndpoint] = RateLimit(limit.remaining - 1, limit.resetAt, window: limit.window);
    }
  }

  /// Whether X refused the login [loginId] of the account.
  bool isRefused(AccountEndpoint accountEndpoint, {required String loginId}) {
    final refusals = [_rejected[accountEndpoint.account], _forbidden[accountEndpoint]].nonNulls;
    // A new login gives the account a new id
    return refusals.any((refusal) => refusal.loginId == loginId);
  }

  void record(
    AccountEndpoint accountEndpoint,
    http.Response response, {
    required int sent,
    required DateTime now,
    required String loginId,
  }) {
    final limit = RateLimit.fromHeaders(response.headers, now);
    final status = response.statusCode;
    if (status == 429) {
      _recordRateLimited(accountEndpoint, limit, now);
    } else if (limit != null) {
      _recordQuota(accountEndpoint, limit, now);
    }
    if (status == 401) {
      _rejected[accountEndpoint.account] = (sent: sent, loginId: loginId);
    } else if (status == 403) {
      refuse(accountEndpoint, sent: sent, loginId: loginId);
    } else if (status >= 200 && status < 300) {
      _recordSuccess(accountEndpoint, sent);
    }
  }

  /// Notes that X refused the login [loginId] on the endpoint, until a later success.
  void refuse(AccountEndpoint accountEndpoint, {required int sent, required String loginId}) =>
      _forbidden[accountEndpoint] = (sent: sent, loginId: loginId);

  /// Forgets the quotas and the refusals of [account], once deleted.
  void forget(String account) {
    _limits.removeWhere((accountEndpoint, _) => accountEndpoint.account == account);
    _rejected.remove(account);
    _forbidden.removeWhere((accountEndpoint, _) => accountEndpoint.account == account);
  }

  DateTime? earliestReset(Iterable<AccountEndpoint> accountEndpoints, DateTime now) => accountEndpoints
      .map((accountEndpoint) => limitOf(accountEndpoint, now)?.resetAt)
      .nonNulls
      .sorted((a, b) => a.compareTo(b))
      .firstOrNull;

  /// Keeps the lowest count of the current window.
  void _recordQuota(AccountEndpoint accountEndpoint, RateLimit limit, DateTime now) {
    final known = limitOf(accountEndpoint, now);
    if (known == null) {
      _limits[accountEndpoint] = limit;
    } else if (known.window != null && known.window == limit.window && limit.remaining < known.remaining) {
      _limits[accountEndpoint] = limit;
    }
  }

  void _recordRateLimited(AccountEndpoint accountEndpoint, RateLimit? limit, DateTime now) {
    final known = limitOf(accountEndpoint, now);
    final latest = [known, limit].nonNulls.sorted((a, b) => b.resetAt.compareTo(a.resetAt)).firstOrNull;
    _limits[accountEndpoint] = RateLimit(0, latest?.resetAt ?? now.add(rateLimitFallback), window: latest?.window);
  }

  void _recordSuccess(AccountEndpoint accountEndpoint, int sent) {
    // Only a success sent after the failure ends it
    if ((_rejected[accountEndpoint.account]?.sent ?? sent) < sent) {
      _rejected.remove(accountEndpoint.account);
    }
    if ((_forbidden[accountEndpoint]?.sent ?? sent) < sent) {
      _forbidden.remove(accountEndpoint);
    }
  }
}

typedef _Refusal = ({int sent, String loginId});
