import 'dart:math';

import 'package:quax/database/entities.dart';

/// Picks an account with a credit left, preferring one X did not refuse.
class AccountSelector {
  final List<Account> accounts;
  final bool Function(Account) hasCredit;
  final bool Function(Account) isRefused;

  AccountSelector(this.accounts, {bool Function(Account)? hasCredit, bool Function(Account)? isRefused})
      : hasCredit = hasCredit ?? ((_) => true),
        isRefused = isRefused ?? ((_) => false);

  /// The untried accounts with a credit left, only those X did not refuse if there are any.
  List<Account> pool({required Set<String> tried}) {
    final candidates = accounts.where((a) => !tried.contains(a.id) && hasCredit(a)).toList();
    final notRefused = candidates.where((a) => !isRefused(a)).toList();
    return notRefused.isEmpty ? candidates : notRefused;
  }

  Account? pick({required Set<String> tried}) {
    final choices = pool(tried: tried);
    return choices.isEmpty ? null : choices[Random().nextInt(choices.length)];
  }
}
