import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:logging/logging.dart';
import 'package:quax/client/account_selector.dart';
import 'package:quax/database/entities.dart';

final _log = Logger('accounts');

const _accountKeyPrefix = 'account/';
const _secureStorage = FlutterSecureStorage();

// Every request to X picks an account, and reading the secure storage goes through Android each time
Future<List<Account>>? _accounts;

Future<List<Account>> getAccounts() => _accounts ??= _readLatestAccounts();

Future<List<Account>> _readLatestAccounts() {
  late final Future<List<Account>> read;
  read = _readAccounts()
      .then((accounts) {
        // A read started before a change must not bring back the accounts it read
        if (identical(_accounts, read)) _known = accounts;
        return accounts;
      })
      .onError((error, stackTrace) {
        _accounts = null;
        return Future.error(error!, stackTrace);
      });
  return read;
}

List<Account> _known = const [];

/// The accounts as last read, for code that cannot wait for [getAccounts]. Empty until it first read them.
List<Account> get knownAccounts => _known;

final _changes = StreamController<void>.broadcast();

/// Tells when accounts were saved, deleted or copied out of the database, once [knownAccounts] was read again.
Stream<void> get accountsChanged => _changes.stream;

Future<void> _changed() async {
  _accounts = null;
  await getAccounts().then(
    (_) {},
    onError: (Object error, StackTrace stackTrace) => _log.warning('Could not read the accounts', error, stackTrace),
  );
  _changes.add(null);
}

Future<List<Account>> _readAccounts() async {
  final entries = await _secureStorage.readAll();
  return entries.entries
      .where((entry) => entry.key.startsWith(_accountKeyPrefix))
      .map((entry) => Account.fromMap(jsonDecode(entry.value)))
      .toList();
}

/// Decoded auth header for a random account, or null if there is none.
/// Used by one-shot requests (e.g. translation) that don't drive the retry loop.
Future<Map<dynamic, dynamic>?> pickAuthHeader() async {
  final accounts = await getAccounts();
  final account = AccountSelector(accounts).pick(tried: <String>{});
  if (account == null) {
    return null;
  }
  return json.decode(account.authHeader);
}

/// Saves [account] in place of any session saved before for the same account of X, so logging in again leaves a single,
/// fresh one. It keeps the profile saved before when X gave none, as for a suspended account.
Future<void> saveAccount(Account account) async {
  final replaced = (await getAccounts()).where((saved) => _isSameUser(saved, account)).toList();
  final known = replaced.firstOrNull;
  await _writeAccount(account.screenName == null && known != null
      ? account.withProfile(screenName: known.screenName, name: known.name, pictureUrl: known.pictureUrl)
      : account);
  for (final saved in replaced.where((saved) => saved.id != account.id)) {
    await _secureStorage.delete(key: _accountKey(saved.id));
  }
  await _changed();
}

/// Saves an [account] of a backup, unless it is logged in already: X may have ended the older session of the backup.
Future<void> restoreAccount(Account account) async {
  if ((await getAccounts()).any((saved) => _isSameUser(saved, account))) return;
  await saveAccount(account);
}

bool _isSameUser(Account a, Account b) =>
    a.userId != null && a.userId == b.userId ||
    a.screenName != null && a.screenName?.toLowerCase() == b.screenName?.toLowerCase();

/// Saves [account] over its saved version, unless it was deleted meanwhile.
Future<void> updateAccount(Account account) async {
  if (!await _secureStorage.containsKey(key: _accountKey(account.id))) return;
  await _writeAccount(account);
  await _changed();
}

Future<void> copyAccountsToSecureStorage(List<Account> accounts) async {
  try {
    for (final account in accounts) {
      await _writeAccount(account);
    }
  } catch (e, stackTrace) {
    _log.severe('Could not copy the accounts to the secure storage', e, stackTrace);
  }
  await _changed();
}

Future<void> deleteAccount(String id) async {
  await _secureStorage.delete(key: _accountKey(id));
  await _changed();
}

Future<void> _writeAccount(Account account) =>
    _secureStorage.write(key: _accountKey(account.id), value: jsonEncode(account.toMap()));

// The id of an account is its CSRF token, and the secure storage leaves the names of its keys readable
String _accountKey(String id) => '$_accountKeyPrefix${sha256.convert(utf8.encode(id))}';

@visibleForTesting
void forgetCachedAccounts() {
  _accounts = null;
  _known = const [];
}
