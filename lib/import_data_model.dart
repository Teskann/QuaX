import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/subscriptions/subscription_kind.dart';
import 'package:logging/logging.dart';
import 'package:sqflite/sqflite.dart';

class ImportDataModel extends ChangeNotifier {
  static final log = Logger('HomeModel');

  /// Adds [data] to the tables it is keyed by, after emptying the [replacedTables].
  Future importData(Map<String, List<ToMappable>> data, {Set<String> replacedTables = const {}}) async {
    var database = await Repository.writable();

    var batch = database.batch();

    for (final table in replacedTables) {
      // The main feed is never in a backup
      final isGroups = table == tableSubscriptionGroup;
      batch.delete(table, where: isGroups ? 'id != ?' : null, whereArgs: isGroups ? [followingFeedId] : null);
      if (table == tableSavedTweet) batch.delete(tableSavedTweetFolderMember);
    }

    for (var pair in data.entries) {
      for (var datum in pair.value) {
        if (datum is SavedTweet) {
          _importSavedTweet(batch, datum);
        } else if (datum is SubscriptionGroup) {
          _importGroup(batch, datum);
        } else {
          batch.insert(pair.key, datum.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      log.info('Imported data into ${pair.key}');
    }

    if (replacedTables.isNotEmpty) _deleteBrokenLinks(batch, replacedTables);

    await batch.commit();
  }

  /// Takes the subscriptions that are gone out of the groups, and the saved posts out of the folders that are gone.
  void _deleteBrokenLinks(Batch batch, Set<String> replacedTables) {
    batch.delete(tableSubscriptionGroupMember, where: 'group_id NOT IN (SELECT id FROM $tableSubscriptionGroup)');
    for (final kind in SubscriptionKind.values) {
      batch.delete(tableSubscriptionGroupMember,
          where: 'kind = ? AND profile_id NOT IN (SELECT id FROM ${kind.table})', whereArgs: [kind.name]);
    }
    // Otherwise, a missing folder can still come from another backup
    if (replacedTables.contains(tableSavedTweetFolder)) {
      batch.delete(tableSavedTweetFolderMember, where: 'folder_id NOT IN (SELECT id FROM $tableSavedTweetFolder)');
    }
  }

  // A group already there keeps what a backup does not hold, such as the position in its feed
  void _importGroup(Batch batch, SubscriptionGroup group) {
    final row = group.toMap();
    batch.insert(tableSubscriptionGroup, row, conflictAlgorithm: ConflictAlgorithm.ignore);
    batch.update(tableSubscriptionGroup, row, where: 'id = ?', whereArgs: [group.id]);
  }

  // A post already saved, or saved in several backups, keeps all its folders and the earliest date it was saved
  void _importSavedTweet(Batch batch, SavedTweet tweet) {
    final row = tweet.toMap();
    batch.rawInsert(
        'INSERT OR REPLACE INTO $tableSavedTweet (id, content, user_id, saved_at) VALUES (?, ?, ?, '
        'MIN(COALESCE(?, CURRENT_TIMESTAMP), COALESCE((SELECT saved_at FROM $tableSavedTweet WHERE id = ?), CURRENT_TIMESTAMP)))',
        [row['id'], row['content'], row['user_id'], row['saved_at'], row['id']]);
    for (final folderId in tweet.folderIds) {
      batch.insert(tableSavedTweetFolderMember, {'folder_id': folderId, 'tweet_id': tweet.id},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }
}
