import 'package:flutter/foundation.dart';
import 'package:quax/client/rate_limit_tracker.dart';

enum AccountStatus { suspended, sessionExpired }

/// In-memory record of the accounts X refuses, and why.
class AccountStatusTracker {
  // By endpoint, as X may refuse a suspended account on some of them only
  static final Map<AccountEndpoint, AccountStatus> _refusals = {};

  /// Why X refuses [accountId], or null as long as it is not known to.
  static AccountStatus? of(String accountId) {
    final statuses = _refusals.entries.where((refusal) => refusal.key.accountId == accountId).map((e) => e.value);
    return statuses.contains(AccountStatus.suspended) ? AccountStatus.suspended : statuses.firstOrNull;
  }

  static void recordRefusal(AccountEndpoint accountEndpoint, AccountStatus status) => _refusals[accountEndpoint] = status;

  static void recordAnswer(AccountEndpoint accountEndpoint) => _refusals.removeWhere((refused, status) =>
      refused == accountEndpoint ||
      // A session that expired works nowhere, so any answer proves that this one still works
      status == AccountStatus.sessionExpired && refused.accountId == accountEndpoint.accountId);

  @visibleForTesting
  static void forget() => _refusals.clear();
}
