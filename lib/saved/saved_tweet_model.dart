import 'dart:convert';

import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:logging/logging.dart';
import 'package:sqflite/sqflite.dart';

class SavedTweetModel extends Store<List<SavedTweet>> {
  static final log = Logger('SavedTweetModel');

  SavedTweetModel() : super([]);

  bool isSaved(String id) {
    return state.any((e) => e.id == id);
  }

  Set<String> folderIdsOf(String id) => state.where((e) => e.id == id).firstOrNull?.folderIds ?? const {};

  /// Puts a post in a folder, next to the ones it is already in, and saves it first if needed.
  Future<void> saveToFolder(String id, String? user, Map<String, dynamic> content, String folderId) async {
    final database = await Repository.writable();
    final encodedContent = jsonEncode(content);

    final batch = database.batch()
      ..insert(tableSavedTweet, {'id': id, 'user_id': user, 'content': encodedContent},
          conflictAlgorithm: ConflictAlgorithm.ignore)
      ..insert(tableSavedTweetFolderMember, {'folder_id': folderId, 'tweet_id': id},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    await batch.commit(noResult: true);

    if (isSaved(id)) {
      _updateFolderIds(id, (folderIds) => {...folderIds, folderId});
    } else {
      update([SavedTweet(id: id, user: user, content: encodedContent, folderIds: {folderId}), ...state], force: true);
    }
  }

  Future<void> removeFromFolder(String id, String folderId) async {
    final database = await Repository.writable();

    await database.delete(tableSavedTweetFolderMember,
        where: 'folder_id = ? AND tweet_id = ?', whereArgs: [folderId, id]);

    _updateFolderIds(id, (folderIds) => folderIds.difference({folderId}));
  }

  void _updateFolderIds(String id, Set<String> Function(Set<String> folderIds) change) => update(
      state.map((e) => e.id == id ? e.copyWith(folderIds: change(e.folderIds)) : e).toList(),
      force: true);

  Future<void> deleteSavedTweet(String id) async {
    var database = await Repository.writable();

    final batch = database.batch()
      ..delete(tableSavedTweetFolderMember, where: 'tweet_id = ?', whereArgs: [id])
      ..delete(tableSavedTweet, where: 'id = ?', whereArgs: [id]);
    await batch.commit(noResult: true);
    state.removeWhere((e) => e.id == id);

    update(state, force: true);
  }

  Future<void> listSavedTweets() async {
    log.info('Listing saved tweets');

    await execute(_readSavedTweets);
  }

  Future<List<SavedTweet>> _readSavedTweets() async {
    final database = await Repository.readOnly();

    // A single query, as a post saved between two of them would be listed without its folders
    final rows = await database.rawQuery('SELECT *, '
        '(SELECT group_concat(folder_id) FROM $tableSavedTweetFolderMember WHERE tweet_id = id) AS folder_ids '
        'FROM $tableSavedTweet ORDER BY saved_at DESC');

    return rows
        .map((row) => SavedTweet.fromMap({...row, 'folder_ids': (row['folder_ids'] as String?)?.split(',')}))
        .toList();
  }

  /// Reloads without entering the loading state, so the current list stays visible
  /// until the fresh data is ready (used for pull-to-refresh).
  Future<void> refreshSavedTweets() async {
    log.info('Refreshing saved tweets');

    update(await _readSavedTweets(), force: true);
  }

  Future<void> saveTweet(String id, String? user, Map<String, dynamic> content) async {
    log.info('Saving tweet with the ID $id');

    var database = await Repository.writable();
    var encodedContent = jsonEncode(content);

    await database.insert(tableSavedTweet, {'id': id, 'user_id': user, 'content': encodedContent},
        conflictAlgorithm: ConflictAlgorithm.replace);
    update([
      SavedTweet(id: id, user: user, content: encodedContent, folderIds: folderIdsOf(id)),
      ...state.where((e) => e.id != id)
    ], force: true);
  }
}
