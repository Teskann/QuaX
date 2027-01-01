import 'dart:convert';

import 'package:quax/client/accounts.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/group_model.dart';
import 'package:logging/logging.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_migration_plan/migration/sql.dart';
import 'package:sqflite_migration_plan/sqflite_migration_plan.dart';
import 'package:uuid/uuid.dart';

const String databaseName = 'quax.db';

const String tableFeedGroupChunk = 'feed_group_chunk';
const String tableFeedGroupChunkRefresh = 'feed_group_chunk_refresh';
// Dropped in version 30
const String tableFeedGroupCursor = 'feed_group_cursor';

const String tableSavedTweet = 'saved_tweet';
const String tableSavedTweetFolder = 'saved_tweet_folder';
const String tableSavedTweetFolderMember = 'saved_tweet_folder_member';
const String tableLikedTweet = 'liked_tweet';
const String tableSearchSubscription = 'search_subscription';
const String tableCommunitySubscription = 'community_subscription';
const String tableListSubscription = 'list_subscription';
const String tableSearchSubscriptionGroupMember = 'search_subscription_group_member';
const String tableSubscription = 'subscription';
const String tableSubscriptionGroup = 'subscription_group';
const String tableSubscriptionGroupMember = 'subscription_group_member';

// Only the migrations read it: the accounts are in the secure storage since version 34
const String tableAccounts = 'accounts';

const String tableInstalledVersion = 'installed_version';

const int databaseVersion = 36;

class Repository {
  static final log = Logger('Repository');

  static Future<Database> readOnly() async {
    return openDatabase(databaseName, readOnly: true, singleInstance: false);
  }

  static Future<Database> writable() async {
    return openDatabase(databaseName, onConfigure: _writeAhead);
  }

  /// Lets the reads go on while a write runs, and the other way round.
  static Future<void> _writeAhead(Database database) => database.setJournalMode('WAL');

  static MigrationPlan migrationPlan() {
    return MigrationPlan({
      2: [
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS following (id INTEGER PRIMARY KEY, screen_name VARCHAR, name VARCHAR, profile_image_url_https VARCHAR, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)'),
      ],
      3: [
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS following_group (id INTEGER PRIMARY KEY, name VARCHAR NOT NULL, icon VARCHAR NOT NULL, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)'),
        SqlMigration('CREATE TABLE IF NOT EXISTS following_group_profile (group_id INTEGER, profile_id INTEGER)')
      ],
      4: [
        // Change the following table's "id" field to be a VARCHAR
        SqlMigration('ALTER TABLE following RENAME TO following_old'),
        SqlMigration(
            'CREATE TABLE following (id VARCHAR PRIMARY KEY, screen_name VARCHAR, name VARCHAR, profile_image_url_https VARCHAR, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)'),
        SqlMigration(
            'INSERT INTO following (id, screen_name, name, profile_image_url_https, created_at) SELECT id, screen_name, name, profile_image_url_https, created_at FROM following_old'),
        SqlMigration('DROP TABLE following_old')
      ],
      5: [
        // Change the following_group_profile table's "profile_id" field to be a VARCHAR to match the referenced table
        SqlMigration('ALTER TABLE following_group_profile RENAME TO following_group_profile_old'),
        SqlMigration('CREATE TABLE following_group_profile (group_id INTEGER, profile_id VARCHAR)'),
        SqlMigration(
            'INSERT INTO following_group_profile (group_id, profile_id) SELECT group_id, profile_id FROM following_group_profile_old'),
        SqlMigration('DROP TABLE following_group_profile_old')
      ],
      6: [
        // Rename the old following tables to match the names in the UI
        SqlMigration('ALTER TABLE following RENAME TO $tableSubscription'),
        SqlMigration('ALTER TABLE following_group RENAME TO $tableSubscriptionGroup'),
        SqlMigration('ALTER TABLE following_group_profile RENAME TO $tableSubscriptionGroupMember'),
      ],
      7: [
        // Add the table for saved tweets
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS $tableSavedTweet (id VARCHAR PRIMARY KEY, content TEXT NOT NULL, saved_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)',
            reverseSql: 'DROP TABLE $tableSavedTweet')
      ],
      8: [
        // Add a primary key to the $TABLE_SUBSCRIPTION_GROUP_MEMBER table to prevent duplicates
        SqlMigration('ALTER TABLE $tableSubscriptionGroupMember RENAME TO ${tableSubscriptionGroupMember}_old'),
        SqlMigration(
            'CREATE TABLE $tableSubscriptionGroupMember (group_id INTEGER, profile_id VARCHAR, CONSTRAINT pk_$tableSubscriptionGroupMember PRIMARY KEY (group_id, profile_id))'),
        SqlMigration(
            'INSERT INTO $tableSubscriptionGroupMember (group_id, profile_id) SELECT group_id, profile_id FROM ${tableSubscriptionGroupMember}_old'),
        SqlMigration('DROP TABLE ${tableSubscriptionGroupMember}_old')
      ],
      9: [
        // Add a new ID field for subscription groups for a UUID to determine uniqueness across devices
        SqlMigration('ALTER TABLE $tableSubscriptionGroup ADD COLUMN uuid VARCHAR NULL'),
        SqlMigration('ALTER TABLE $tableSubscriptionGroupMember ADD COLUMN group_uuid VARCHAR NULL'),

        // Generate a UUID for each existing subscription group
        Migration(Operation((db) async {
          var uuid = const Uuid();

          // Update the existing subscription group and all of its members with the new ID
          var groups = await db.query(tableSubscriptionGroup);
          for (var group in groups) {
            var oldId = group['id'];
            var newId = uuid.v4();

            db.update(tableSubscriptionGroup, {'uuid': newId}, where: 'id = ?', whereArgs: [oldId]);

            db.update(tableSubscriptionGroupMember, {'group_uuid': newId}, where: 'group_id = ?', whereArgs: [oldId]);
          }
        })),

        // Replace the old ID fields with the new ones
        SqlMigration('ALTER TABLE $tableSubscriptionGroup RENAME TO ${tableSubscriptionGroup}_old'),
        SqlMigration(
            'CREATE TABLE $tableSubscriptionGroup (id VARCHAR PRIMARY KEY, name VARCHAR NOT NULL, icon VARCHAR NOT NULL, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)'),
        SqlMigration(
            'INSERT INTO $tableSubscriptionGroup (id, name, icon, created_at) SELECT uuid, name, icon, created_at FROM ${tableSubscriptionGroup}_old'),

        SqlMigration('ALTER TABLE $tableSubscriptionGroupMember RENAME TO ${tableSubscriptionGroupMember}_old'),
        SqlMigration(
            'CREATE TABLE $tableSubscriptionGroupMember (group_id VARCHAR, profile_id VARCHAR, CONSTRAINT pk_$tableSubscriptionGroupMember PRIMARY KEY (group_id, profile_id))'),
        SqlMigration(
            'INSERT INTO $tableSubscriptionGroupMember (group_id, profile_id) SELECT group_uuid, profile_id FROM ${tableSubscriptionGroupMember}_old'),
      ],
      10: [
        // Drop the old subscription group tables now that we've replaced the IDs
        SqlMigration('DROP TABLE ${tableSubscriptionGroup}_old'),
        SqlMigration('DROP TABLE ${tableSubscriptionGroupMember}_old'),
      ],
      11: [
        // Add columns for the subscription group settings
        SqlMigration('ALTER TABLE $tableSubscriptionGroup ADD COLUMN include_replies BOOLEAN DEFAULT true'),
        SqlMigration('ALTER TABLE $tableSubscriptionGroup ADD COLUMN include_retweets BOOLEAN DEFAULT true')
      ],
      12: [
        // Insert a dummy record for the "All" subscription group
        Migration(Operation((db) async {
          await db.insert(tableSubscriptionGroup, {'id': '-1', 'name': 'All', 'icon': 'rss_feed'},
              conflictAlgorithm: ConflictAlgorithm.replace);
        }), reverse: Operation((db) async {
          await db.delete(tableSubscriptionGroup, where: 'id = ?', whereArgs: ['-1']);
        })),
      ],
      13: [
        // Duplicate migration 12, as some people had deleted the "All" group when it displayed twice in the groups list
        Migration(Operation((db) async {
          await db.insert(tableSubscriptionGroup, {'id': '-1', 'name': 'All', 'icon': 'rss_feed'},
              conflictAlgorithm: ConflictAlgorithm.replace);
        }), reverse: Operation((db) async {
          await db.delete(tableSubscriptionGroup, where: 'id = ?', whereArgs: ['-1']);
        })),
      ],
      14: [
        // Add a "verified" column to the subscriptions table
        SqlMigration('ALTER TABLE $tableSubscription ADD COLUMN verified BOOLEAN DEFAULT 0',
            reverseSql: 'ALTER TABLE $tableSubscription DROP COLUMN verified')
      ],
      15: [
        // Re-apply migration 14 in a different way, as it looks like it didn't apply for some people
        SqlMigration('ALTER TABLE $tableSubscription RENAME TO ${tableSubscription}_old'),
        SqlMigration(
            'CREATE TABLE $tableSubscription (id VARCHAR PRIMARY KEY, screen_name VARCHAR, name VARCHAR, profile_image_url_https VARCHAR, verified BOOLEAN DEFAULT 0, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)'),
        SqlMigration(
            'INSERT INTO $tableSubscription (id, screen_name, name, profile_image_url_https, created_at) SELECT id, screen_name, name, profile_image_url_https, created_at FROM ${tableSubscription}_old'),
        SqlMigration('DROP TABLE ${tableSubscription}_old'),
      ],
      16: [
        // Add a "color" column to the subscription groups table, and set a default icon for existing groups
        SqlMigration('ALTER TABLE $tableSubscriptionGroup ADD COLUMN color INT DEFAULT NULL',
            reverseSql: 'ALTER TABLE $tableSubscriptionGroup DROP COLUMN color'),

        Migration(Operation((db) async {
          await db.update(tableSubscriptionGroup, {'icon': defaultGroupIcon},
              where: "icon IS NULL OR icon = '' OR icon = ?", whereArgs: ['rss_feed']);
        }))
      ],
      17: [
        // Add some tables to temporarily store feed chunks, used for caching and pagination
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS $tableFeedGroupCursor (id INTEGER PRIMARY KEY, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)',
            reverseSql: 'DROP TABLE $tableFeedGroupCursor'),
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS $tableFeedGroupChunk (cursor_id INTEGER NOT NULL, hash VARCHAR NOT NULL, cursor_top VARCHAR, cursor_bottom VARCHAR, response VARCHAR, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)',
            reverseSql: 'DROP TABLE $tableFeedGroupChunk'),
      ],
      18: [
        // Add support for saving searches
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS $tableSearchSubscription (id VARCHAR PRIMARY KEY, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)',
            reverseSql: 'DROP TABLE $tableSearchSubscription'),
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS $tableSearchSubscriptionGroupMember (group_id VARCHAR, search_id VARCHAR, CONSTRAINT pk_$tableSearchSubscription PRIMARY KEY (group_id, search_id))',
            reverseSql: 'DROP TABLE $tableSearchSubscriptionGroupMember'),
      ],
      19: [
        // Add a new column for saved tweet user IDs, and extract them from all existing records
        SqlMigration('ALTER TABLE $tableSavedTweet ADD COLUMN user_id VARCHAR DEFAULT NULL',
            reverseSql: 'ALTER TABLE $tableSavedTweet DROP COLUMN user_id'),
        Migration(Operation((db) async {
          var tweets = await db.query(tableSavedTweet, columns: ['id', 'content']);
          var batch = db.batch();

          for (var tweet in tweets) {
            var content = tweet['content'] as String?;
            if (content == null) {
              continue;
            }

            var decodedTweet = jsonDecode(content);
            if (decodedTweet == null) {
              continue;
            }

            var userId = decodedTweet['user']?['id_str'] as String?;
            if (userId != null) {
              batch.update(tableSavedTweet, {'user_id': userId}, where: 'id = ?', whereArgs: [tweet['id']]);
            }
          }

          await batch.commit();
        })),
      ],
      20: [
        Migration(Operation((db) async {
          await db.update(tableSubscriptionGroup, {'icon': defaultGroupIcon},
              where: "icon IS NULL OR icon = '' OR icon = ?", whereArgs: ['rss']);
        }))
      ],
      21: [
        // create table for storing twitter accounts
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS $tableAccounts (id TEXT PRIMARY KEY, password TEXT, email TEXT, auth_header VARCHAR)'),
      ],
      22: [
        // Add screen_name column and remove password/email columns from accounts table
        SqlMigration('ALTER TABLE $tableAccounts RENAME TO ${tableAccounts}_old'),
        SqlMigration(
            'CREATE TABLE $tableAccounts (id TEXT PRIMARY KEY, auth_header VARCHAR, screen_name VARCHAR DEFAULT NULL)'),
        SqlMigration('INSERT INTO $tableAccounts (id, auth_header) SELECT id, auth_header FROM ${tableAccounts}_old'),
        SqlMigration('DROP TABLE ${tableAccounts}_old'),
      ],
      23: [
        SqlMigration('ALTER TABLE $tableSubscription ADD COLUMN in_feed BOOLEAN DEFAULT 1'),
      ],
      24: [
        // Account not-found health columns for the selection strategy (timestamp as ISO-8601 TEXT).
        // Rate-limit (429) state is tracked in memory per endpoint, not persisted.
        SqlMigration('ALTER TABLE $tableAccounts ADD COLUMN last_not_found_at TEXT DEFAULT NULL'),
        SqlMigration('ALTER TABLE $tableAccounts ADD COLUMN consecutive_not_found INTEGER DEFAULT 0'),
      ],
      25: [
        // Folders for saved posts: a folder table plus a nullable folder_id on saved tweets.
        // A saved post belongs to at most one folder (NULL means "unfiled").
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS $tableSavedTweetFolder (id VARCHAR PRIMARY KEY, name VARCHAR NOT NULL, position INTEGER DEFAULT 0, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)',
            reverseSql: 'DROP TABLE $tableSavedTweetFolder'),
        SqlMigration('ALTER TABLE $tableSavedTweet ADD COLUMN folder_id VARCHAR DEFAULT NULL',
            reverseSql: 'ALTER TABLE $tableSavedTweet DROP COLUMN folder_id'),
      ],
      26: [
        // Liked posts: a local-only table mirroring saved_tweet. A "like" never leaves the device.
        SqlMigration(
            'CREATE TABLE IF NOT EXISTS $tableLikedTweet (id VARCHAR PRIMARY KEY, content TEXT NOT NULL, user_id VARCHAR DEFAULT NULL, liked_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)',
            reverseSql: 'DROP TABLE $tableLikedTweet'),
      ],
      27: [
        // Drop the account not-found health columns: only 429s count, and they are tracked in memory.
        // Rebuilt rather than DROP COLUMN, which older SQLite versions on Android don't support.
        SqlMigration('ALTER TABLE $tableAccounts RENAME TO ${tableAccounts}_old'),
        SqlMigration(
            'CREATE TABLE $tableAccounts (id TEXT PRIMARY KEY, auth_header VARCHAR, screen_name VARCHAR DEFAULT NULL)'),
        SqlMigration(
            'INSERT INTO $tableAccounts (id, auth_header, screen_name) SELECT id, auth_header, screen_name FROM ${tableAccounts}_old'),
        SqlMigration('DROP TABLE ${tableAccounts}_old'),
      ],
      28: [
        SqlMigration('ALTER TABLE $tableSubscriptionGroup ADD COLUMN include_group_members BOOLEAN DEFAULT true'),
      ],
      29: [
        // The version of the last release notes the user hid
        SqlMigration('CREATE TABLE IF NOT EXISTS $tableInstalledVersion (version VARCHAR NOT NULL)',
            reverseSql: 'DROP TABLE $tableInstalledVersion'),
      ],
      30: [
        // Older SQLite versions on Android cannot drop a column, so the table is rebuilt
        SqlMigration('ALTER TABLE $tableFeedGroupChunk RENAME TO ${tableFeedGroupChunk}_old'),
        SqlMigration(
            'CREATE TABLE $tableFeedGroupChunk (hash VARCHAR NOT NULL, cursor_bottom VARCHAR, response VARCHAR, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)'),
        SqlMigration(
            'INSERT INTO $tableFeedGroupChunk (hash, cursor_bottom, response, created_at) SELECT hash, cursor_bottom, response, created_at FROM ${tableFeedGroupChunk}_old ORDER BY cursor_id, rowid'),
        SqlMigration('DROP TABLE ${tableFeedGroupChunk}_old'),
        SqlMigration('DROP TABLE IF EXISTS $tableFeedGroupCursor'),
        SqlMigration('ALTER TABLE $tableSubscriptionGroup ADD COLUMN feed_position VARCHAR DEFAULT NULL'),
      ],
      31: [
        // A group member is a kind of subscription and its id, as ids of different kinds may be equal
        SqlMigration('ALTER TABLE $tableSubscriptionGroupMember RENAME TO ${tableSubscriptionGroupMember}_old'),
        SqlMigration(
            'CREATE TABLE $tableSubscriptionGroupMember (group_id VARCHAR, profile_id VARCHAR, kind VARCHAR NOT NULL DEFAULT \'user\', CONSTRAINT pk_$tableSubscriptionGroupMember PRIMARY KEY (group_id, kind, profile_id))'),
        SqlMigration(
            "INSERT INTO $tableSubscriptionGroupMember (group_id, profile_id, kind) SELECT group_id, profile_id, 'user' FROM ${tableSubscriptionGroupMember}_old WHERE profile_id IN (SELECT id FROM $tableSubscription) OR profile_id NOT IN (SELECT id FROM $tableSearchSubscription)"),
        SqlMigration(
            "INSERT INTO $tableSubscriptionGroupMember (group_id, profile_id, kind) SELECT group_id, profile_id, 'search' FROM ${tableSubscriptionGroupMember}_old WHERE profile_id IN (SELECT id FROM $tableSearchSubscription)"),
        SqlMigration('DROP TABLE ${tableSubscriptionGroupMember}_old'),
        // Search members have always been stored with the others: this table stayed empty
        SqlMigration('DROP TABLE IF EXISTS $tableSearchSubscriptionGroupMember'),
      ],
      32: [
        SqlMigration(
            'CREATE TABLE $tableCommunitySubscription (id VARCHAR PRIMARY KEY, name VARCHAR NOT NULL, banner_url VARCHAR, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)',
            reverseSql: 'DROP TABLE $tableCommunitySubscription'),
      ],
      33: [
        SqlMigration(
            'CREATE TABLE $tableListSubscription (id VARCHAR PRIMARY KEY, name VARCHAR NOT NULL, banner_url VARCHAR, created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)',
            reverseSql: 'DROP TABLE $tableListSubscription'),
      ],
      34: [
        Migration(Operation(_moveAccountsToSecureStorage)),
      ],
      35: [
        // Times in milliseconds
        SqlMigration(
            'CREATE TABLE $tableFeedGroupChunkRefresh ('
            'hash VARCHAR PRIMARY KEY, refreshed_at INTEGER, attempted_at INTEGER NOT NULL, '
            'has_unrelated_posts INTEGER NOT NULL DEFAULT 0)',
            reverseSql: 'DROP TABLE $tableFeedGroupChunkRefresh'),
        // The chunks already cached were loaded once, at the time of their newest page
        SqlMigration('INSERT INTO $tableFeedGroupChunkRefresh (hash, refreshed_at, attempted_at) '
            'SELECT hash, loaded_at, loaded_at FROM ('
            "SELECT hash, strftime('%s', MAX(created_at)) * 1000 AS loaded_at "
            'FROM $tableFeedGroupChunk GROUP BY hash)'),
      ],
      36: [
        // A saved post can be in several folders, or in none ("unfiled")
        SqlMigration('CREATE TABLE $tableSavedTweetFolderMember ('
            'tweet_id VARCHAR NOT NULL, folder_id VARCHAR NOT NULL, PRIMARY KEY (tweet_id, folder_id))'),
        SqlMigration('INSERT INTO $tableSavedTweetFolderMember (folder_id, tweet_id) '
            'SELECT folder_id, id FROM $tableSavedTweet WHERE folder_id IS NOT NULL'),
        // Older SQLite versions on Android cannot drop a column, so the table is rebuilt
        SqlMigration('ALTER TABLE $tableSavedTweet RENAME TO ${tableSavedTweet}_old'),
        SqlMigration(
            'CREATE TABLE $tableSavedTweet (id VARCHAR PRIMARY KEY, content TEXT NOT NULL, user_id VARCHAR DEFAULT NULL, saved_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP)'),
        SqlMigration('INSERT INTO $tableSavedTweet (id, content, user_id, saved_at) '
            'SELECT id, content, user_id, saved_at FROM ${tableSavedTweet}_old'),
        SqlMigration('DROP TABLE ${tableSavedTweet}_old'),
      ],
    });
  }

  /// Moves the authentication cookies of the accounts to the secure storage, encrypted by a key Android keeps. They
  /// leave the database even when the secure storage fails, and the user then logs in again.
  static Future<void> _moveAccountsToSecureStorage(Database db) async {
    await copyAccountsToSecureStorage((await db.query(tableAccounts)).map(Account.fromMap).toList());
    // Overwrites the cookies on disk instead of only marking their pages as free
    await db.execute('PRAGMA secure_delete = ON');
    await db.execute('DROP TABLE $tableAccounts');
  }

  Future<bool> migrate() async {
    final plan = migrationPlan();
    await openDatabase(
      databaseName,
      onConfigure: _writeAhead,
      version: databaseVersion,
      onUpgrade: plan.call,
      onCreate: plan.call,
      onDowngrade: plan.call,
    );

    log.info('Finished migrating database');

    return true;
  }
}
