import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

class SavedTweetFolderModel extends Store<List<SavedTweetFolder>> {
  static final log = Logger('SavedTweetFolderModel');

  SavedTweetFolderModel() : super([]);

  Future<void> listFolders() async {
    log.info('Listing saved tweet folders');

    await execute(() async {
      var database = await Repository.readOnly();

      return (await database.query(tableSavedTweetFolder, orderBy: 'position ASC, created_at ASC'))
          .map((e) => SavedTweetFolder.fromMap(e))
          .toList();
    });
  }

  Future<SavedTweetFolder> createFolder(String name) async {
    var database = await Repository.writable();

    var folder =
        SavedTweetFolder(id: const Uuid().v4(), name: name, position: state.length, createdAt: DateTime.now());

    await database.insert(tableSavedTweetFolder, folder.toMap());
    update([...state, folder], force: true);

    return folder;
  }

  Future<void> updateFolder(String id, String name) async {
    var database = await Repository.writable();

    await database.update(tableSavedTweetFolder, {'name': name}, where: 'id = ?', whereArgs: [id]);

    update(state.map((e) => e.id == id ? e.copyWith(name: name) : e).toList(), force: true);
  }

  /// Deletes a folder. Its posts stay saved, and become "unfiled" when they are in no other folder.
  Future<void> deleteFolder(String id) async {
    var database = await Repository.writable();

    final batch = database.batch()
      ..delete(tableSavedTweetFolderMember, where: 'folder_id = ?', whereArgs: [id])
      ..delete(tableSavedTweetFolder, where: 'id = ?', whereArgs: [id]);
    await batch.commit(noResult: true);

    update(state.where((e) => e.id != id).toList(), force: true);
  }
}
