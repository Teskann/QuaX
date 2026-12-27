import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/database/entities.dart';

import 'fresh_accounts.dart';

void main() {
  useFreshAccounts();

  Account account(String id, String? screenName) => Account(id: id, authHeader: '{}', screenName: screenName);

  test('Should replace the account saved before when logging in again with it', () async {
    await saveAccount(account('stale-session', 'Alice'));
    await saveAccount(account('other', 'bob'));

    await saveAccount(account('fresh-session', 'alice'));

    final ids = (await getAccounts()).map((a) => a.id);
    expect(ids, unorderedEquals(['fresh-session', 'other']),
        reason: 'The session X ended should be dropped, whatever the case of the screen name, so it is never '
            'picked again, while the other accounts stay');
  });

  test('Should keep the session of an account already logged in when a backup holds an older one', () async {
    await saveAccount(account('working-session', 'alice'));

    await restoreAccount(account('older-session', 'Alice'));
    await restoreAccount(account('other', 'bob'));

    final ids = (await getAccounts()).map((a) => a.id);
    expect(ids, unorderedEquals(['working-session', 'other']),
        reason: 'X may have ended the session of the backup, so only the missing accounts should come from it');
  });

  test('Should keep the name of an account suspended since when logging in again with it', () async {
    await saveAccount(Account(id: 'stale-session', authHeader: '{}', screenName: 'alice', name: 'Alice', userId: '42'));

    await saveAccount(Account(id: 'fresh-session', authHeader: '{}', screenName: null, userId: '42'));

    final saved = (await getAccounts()).map((a) => (a.id, a.screenName, a.name, a.userId));
    expect(saved, [('fresh-session', 'alice', 'Alice', '42')],
        reason: 'X gives no profile for a suspended account, so only its id tells that it is the same one');
  });

  test('Should keep every account saved without a screen name', () async {
    await saveAccount(account('first', null));

    await saveAccount(account('second', null));

    expect((await getAccounts()).map((a) => a.id), unorderedEquals(['first', 'second']),
        reason: 'Accounts saved before screen names were stored have none, and are different accounts');
  });

  test('Should forget an account once deleted', () async {
    await saveAccount(account('kept', 'alice'));
    await saveAccount(account('deleted', 'bob'));
    await getAccounts();

    await deleteAccount('deleted');

    expect((await getAccounts()).map((a) => a.id), ['kept'],
        reason: 'A deleted account should no longer be picked for requests, even though the accounts are cached');
  });

  test('Should not bring back an account deleted while its profile loaded', () async {
    await saveAccount(account('deleted', 'alice'));
    await deleteAccount('deleted');

    await updateAccount(account('deleted', 'alice').withProfile(name: 'Alice', pictureUrl: null));

    expect(await getAccounts(), isEmpty, reason: 'Its session cookies must not be written again');
  });

  test('Should not write the id of an account in the name of its key', () async {
    await saveAccount(account('csrf-token', 'alice'));

    final keys = (await const FlutterSecureStorage().readAll()).keys;
    expect(keys.single, isNot(contains('csrf-token')),
        reason: 'The id is the CSRF token of the session, and the secure storage only encrypts the values');
  });

  group('F34 accounts added or deleted are told at once', () {
    Future<List<String>> idsKnownWhenTold(Future<void> Function() change) async {
      final told = accountsChanged.first.then((_) => knownAccounts.map((a) => a.id).toList());
      await change();
      return told;
    }

    test('Should tell once an account is saved, with it among the known accounts', () async {
      expect(await idsKnownWhenTold(() => saveAccount(account('new', 'alice'))), ['new'],
          reason: 'The refresh takes an added account into its rotation as soon as it is told');
    });

    test('Should tell once an account is deleted, without it among the known accounts', () async {
      await saveAccount(account('deleted', 'alice'));

      expect(await idsKnownWhenTold(() => deleteAccount('deleted')), isEmpty,
          reason: 'The refresh drops a deleted account as soon as it is told');
    });

    test('Should tell once the accounts are copied out of the database', () async {
      expect(await idsKnownWhenTold(() => copyAccountsToSecureStorage([account('copied', 'alice')])), ['copied'],
          reason: 'The accounts of an older version count as soon as they are copied');
    });
  });
}
