import 'package:flutter/foundation.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:logging/logging.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/login_webview.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/profile/profile_model.dart';

// An account that X gives no profile for would otherwise be asked for at each opening of the page
final _askedProfiles = <String>{};

class AccountsModel extends Store<List<Account>> {
  static final _log = Logger('AccountsModel');

  final Future<Profile> Function(String screenName) _profileOf;
  bool _destroyed = false;

  AccountsModel({Future<Profile> Function(String screenName)? profileOf})
      : _profileOf = profileOf ?? Twitter.getProfileByScreenName,
        super([]);

  Future<void> load() async {
    if (_destroyed) return;
    // execute() reports the loading late, and the page would first say that there is no account
    if (state.isEmpty) setLoading(true);
    // The store ignores a list it already holds, but the status of an account may have changed
    await execute(() async => [...await getAccounts()]);
  }

  Future<void> remove(Account account) async {
    await deleteAccount(account.id);
    await forgetLoginSession();
    await load();
  }

  /// Asks X for the name and picture of the accounts saved before QuaX kept them.
  Future<void> fetchMissingProfiles() async {
    for (final account in state.where((account) => account.name == null && account.screenName != null)) {
      if (_destroyed) return;
      if (!_askedProfiles.add(account.id)) continue;
      try {
        final user = (await _profileOf(account.screenName!)).user;
        await updateAccount(account.withProfile(name: user.name, pictureUrl: user.profileImageUrlHttps));
      } catch (error) {
        _log.warning('Could not fetch the profile of an account', error);
      }
      await load();
    }
  }

  @visibleForTesting
  static void forgetAskedProfiles() => _askedProfiles.clear();

  @override
  Future destroy() {
    _destroyed = true;
    return super.destroy();
  }
}
