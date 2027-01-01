import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/database/repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../client/fresh_accounts.dart';

void main() {
  setUpAll(sqfliteFfiInit);
  final plan = Repository.migrationPlan();

  Future<Database> databaseAt(int version) async {
    final database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false));
    addTearDown(database.close);
    await plan(database, 0, version);
    return database;
  }

  Future<void> migrate(Database database, int from, int to) => plan(database, from, to);

  test('Should create a fresh database at the latest version', () async {
    final database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(
            singleInstance: false, version: databaseVersion, onCreate: plan.call));
    addTearDown(database.close);

    expect(await database.getVersion(), databaseVersion, reason: 'A new install should start at the latest schema');
  });

  group('Version 28', () {
    test('Should include the accounts in groups in the feeds that existed before', () async {
      final database = await databaseAt(27);
      await database.insert(tableSubscriptionGroup, {'id': 'group', 'name': 'Group', 'icon': ''});

      await migrate(database, 27, 28);

      final groups = await database.query(tableSubscriptionGroup, columns: ['id', 'include_group_members']);
      expect(groups.map((e) => e['include_group_members']), everyElement(1),
          reason: 'The main feed must keep showing the accounts in groups until the user turns the filter off');
      expect(groups.map((e) => e['id']), containsAll(['-1', 'group']),
          reason: 'The main feed row, where the filter is read, must be migrated along with the groups');
    });

    test('Should include the accounts in groups in a feed created afterwards', () async {
      final database = await databaseAt(28);

      await database.insert(tableSubscriptionGroup, {'id': 'group', 'name': 'Group', 'icon': ''});

      final group = await database.query(tableSubscriptionGroup, where: 'id = ?', whereArgs: ['group']);
      expect(group.single['include_group_members'], 1,
          reason: 'A feed created without the column set must get the default, as the code reads it with == 1');
    });
  });

  group('Version 29', () {
    test('Should store a single installed version', () async {
      final database = await databaseAt(28);

      await migrate(database, 28, 29);
      await database.insert(tableInstalledVersion, {'version': '4.20.1'});

      final rows = await database.query(tableInstalledVersion);
      expect(rows.single['version'], '4.20.1', reason: 'The release notes are computed from this version');
    });
  });

  group('Version 30', () {
    test('Should keep the cached pages of the feeds in their order', () async {
      final database = await databaseAt(29);
      for (final (cursorId, cursor) in [(2, 'second'), (1, 'first')]) {
        await database.insert(tableFeedGroupChunk,
            {'cursor_id': cursorId, 'hash': 'chunk', 'cursor_bottom': cursor, 'response': '[]'});
      }

      await migrate(database, 29, 30);

      final pages =
          await database.query(tableFeedGroupChunk, where: 'hash = ?', whereArgs: ['chunk'], orderBy: 'rowid');
      expect(pages.map((e) => e['cursor_bottom']), ['first', 'second'],
          reason: 'The last page of a chunk gives the cursor its next page starts from');
    });

    test('Should drop the numbers the pages of a feed used to share', () async {
      final database = await databaseAt(30);

      final tables = await database.query('sqlite_master', where: 'name = ?', whereArgs: [tableFeedGroupCursor]);
      expect(tables, isEmpty, reason: 'Each chunk follows its own cursor, so the shared page numbers are useless');
    });

    test('Should open the feeds that existed before at their top', () async {
      final database = await databaseAt(29);

      await migrate(database, 29, 30);

      final feeds = await database.query(tableSubscriptionGroup, columns: ['feed_position']);
      expect(feeds.map((e) => e['feed_position']), everyElement(isNull),
          reason: 'No tweet was remembered yet, so the feeds should open on their newest tweet');
    });
  });

  group('Version 31', () {
    test('Should keep each group member as the account or the saved search it was', () async {
      final database = await databaseAt(30);
      await database.insert(tableSubscription, {'id': '42', 'screen_name': 'dev', 'name': 'Dev'});
      await database.insert(tableSearchSubscription, {'id': 'flutter'});
      for (final member in ['42', 'flutter', 'unfollowed']) {
        await database.insert(tableSubscriptionGroupMember, {'group_id': 'group', 'profile_id': member});
      }

      await migrate(database, 30, 31);

      final members = await database.query(tableSubscriptionGroupMember, orderBy: 'profile_id');
      expect(members.map((m) => (m['profile_id'], m['kind'])), [('42', 'user'), ('flutter', 'search'), ('unfollowed', 'user')],
          reason: 'A group must still show its accounts and saved searches after the update');
    });

    test('Should keep both members when a saved search has the id of an account', () async {
      final database = await databaseAt(30);
      await database.insert(tableSubscription, {'id': '42', 'screen_name': 'dev', 'name': 'Dev'});
      await database.insert(tableSearchSubscription, {'id': '42'});
      await database.insert(tableSubscriptionGroupMember, {'group_id': 'group', 'profile_id': '42'});

      await migrate(database, 30, 31);

      final kinds = (await database.query(tableSubscriptionGroupMember)).map((m) => m['kind']);
      expect(kinds, unorderedEquals(['user', 'search']),
          reason: 'Before the update, such a member stood for both, so the group should keep showing both');
    });
  });

  group('Version 32', () {
    test('Should store the followed communities', () async {
      final database = await databaseAt(31);

      await migrate(database, 31, 32);
      await database.insert(tableCommunitySubscription, {'id': 'c1', 'name': 'Flutter'});

      final rows = await database.query(tableCommunitySubscription);
      expect(rows.single['created_at'], isNotNull, reason: 'The date a community is followed sorts the subscriptions');
    });
  });

  group('Version 33', () {
    test('Should store the followed lists', () async {
      final database = await databaseAt(32);

      await migrate(database, 32, 33);
      await database.insert(tableListSubscription, {'id': 'l1', 'name': 'Flutter'});

      final rows = await database.query(tableListSubscription);
      expect(rows.single['created_at'], isNotNull, reason: 'The date a list is followed sorts the subscriptions');
    });
  });

  group('Version 34', () {
    useFreshAccounts();

    Future<bool> hasAccountsTable(Database database) async =>
        (await database.query('sqlite_master', where: 'name = ?', whereArgs: [tableAccounts])).isNotEmpty;

    Map<String, Object?> row(String id, String? screenName) =>
        {'id': id, 'auth_header': '{"cookie":"$id"}', 'screen_name': screenName};

    test('Should move the accounts to the secure storage', () async {
      final database = await databaseAt(33);
      await database.insert(tableAccounts, row('account', 'me'));

      await migrate(database, 33, 34);

      final account = (await getAccounts()).single;
      expect(account.authHeader, '{"cookie":"account"}',
          reason: 'The user should stay logged in after the update, with the session they had');
      expect(account.screenName, 'me', reason: 'The account list in the settings shows this name');
      expect(await hasAccountsTable(database), isFalse,
          reason: 'The authentication cookies should no longer be readable in the database, nor in its backups');
    });

    test('Should move every account saved before screen names were stored', () async {
      final database = await databaseAt(33);
      await database.insert(tableAccounts, row('first', null));
      await database.insert(tableAccounts, row('second', null));

      await migrate(database, 33, 34);

      expect((await getAccounts()).map((a) => a.id), unorderedEquals(['first', 'second']),
          reason: 'Accounts without a screen name are different accounts, and none should be lost');
    });

    test('Should drop the cookies from the database even when the secure storage fails', () async {
      final database = await databaseAt(33);
      await database.insert(tableAccounts, row('account', 'me'));
      useBrokenSecureStorage();

      await migrate(database, 33, 34);

      expect(await hasAccountsTable(database), isFalse,
          reason: 'A security update must not leave the cookies in clear, even if the user has to log in again');
    });
  });

  group('Version 35', () {
    test('Should know when each cached chunk was last loaded', () async {
      final database = await databaseAt(34);
      final pages = [('chunk', '2026-12-20 10:00:00'), ('chunk', '2026-12-20 11:30:00'), ('other', '2026-12-19 08:00:00')];
      for (final (hash, createdAt) in pages) {
        await database.insert(tableFeedGroupChunk, {'hash': hash, 'response': '[]', 'created_at': createdAt});
      }

      await migrate(database, 34, 35);

      final rows = await database.query(tableFeedGroupChunkRefresh, orderBy: 'hash');
      expect(rows.map((row) => row['hash']), ['chunk', 'other'], reason: 'Each cached chunk should get a single row');
      final refresh = rows.first;
      final newestPage = DateTime.utc(2026, 12, 20, 11, 30).millisecondsSinceEpoch;
      expect(refresh['hash'], 'chunk', reason: 'Each chunk already cached has been loaded at least once');
      expect(refresh['refreshed_at'], newestPage,
          reason: 'Its newest page tells when X last answered, so the chunk is late but not new');
      expect(refresh['attempted_at'], newestPage, reason: 'Its last request is the one of its newest page');
      expect(refresh['has_unrelated_posts'], 0, reason: 'Nothing was known of unrelated posts before');
    });

    test('Should know nothing of chunks never loaded', () async {
      final database = await databaseAt(34);

      await migrate(database, 34, 35);

      expect(await database.query(tableFeedGroupChunkRefresh), isEmpty,
          reason: 'A chunk without a row has never been loaded, and goes first');
    });
  });

  group('Version 36', () {
    test('Should keep the saved posts and the folder each was in', () async {
      final database = await databaseAt(35);
      final filed = {'id': 'filed', 'content': '{"a":1}', 'user_id': 'dogs', 'saved_at': '2026-12-20 10:00:00'};
      final unfiled = {'id': 'unfiled', 'content': '{}', 'user_id': null, 'saved_at': '2026-12-19 08:00:00'};
      await database.insert(tableSavedTweet, {...filed, 'folder_id': 'reading'});
      await database.insert(tableSavedTweet, {...unfiled, 'folder_id': null});

      await migrate(database, 35, 36);

      expect(await database.query(tableSavedTweet, orderBy: 'id'), [filed, unfiled],
          reason: 'No saved post should be lost nor changed by the update');
      expect(await database.query(tableSavedTweetFolderMember), [
        {'folder_id': 'reading', 'tweet_id': 'filed'},
      ], reason: 'A post should stay in its folder, and a post without folder should stay unfiled');
    });

    test('Should still date the posts saved after the update', () async {
      final database = await databaseAt(36);

      await database.insert(tableSavedTweet, {'id': 'new', 'content': '{}'});

      expect((await database.query(tableSavedTweet)).single['saved_at'], isNotNull,
          reason: 'The saved posts are listed by the date they were saved');
    });
  });
}
