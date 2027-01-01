import 'package:flutter_test/flutter_test.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';

import '../group/open_feed.dart';

void main() {
  useFreshDatabase();

  late SavedTweetModel saved;
  late SavedTweetFolderModel folders;
  late String cats;
  late String dogs;

  Future<void> saveToFolder(String folderId) => saved.saveToFolder('post', 'dogs', {}, folderId);

  /// The folders of the post as the app shows them, then as it finds them after a restart.
  Future<List<Set<String>>> folderIdsNowAndAfterRestart() async {
    final restarted = SavedTweetModel();
    await restarted.listSavedTweets();
    return [saved.folderIdsOf('post'), restarted.folderIdsOf('post')];
  }

  setUp(() async {
    saved = SavedTweetModel();
    folders = SavedTweetFolderModel();
    cats = (await folders.createFolder('Cats')).id;
    dogs = (await folders.createFolder('Dogs')).id;
  });

  test('Should save a post once, in every folder picked', () async {
    await Future.wait([saveToFolder(cats), saveToFolder(dogs)]);

    expect(saved.state.map((post) => post.id), ['post'], reason: 'The post should be listed once');
    expect(await folderIdsNowAndAfterRestart(), everyElement({cats, dogs}),
        reason: 'Putting a post in a folder should not take it out of the others');
  });

  test('Should put a post already saved in a folder', () async {
    await saved.saveTweet('post', 'dogs', {});
    await saveToFolder(cats);

    expect(saved.state.map((post) => post.id), ['post'], reason: 'The post should be listed once');
    expect(await folderIdsNowAndAfterRestart(), everyElement({cats}), reason: 'The post should be in the folder');
  });

  test('Should take a post out of one folder only', () async {
    await saveToFolder(cats);
    await saveToFolder(dogs);
    await saved.removeFromFolder('post', cats);

    expect(await folderIdsNowAndAfterRestart(), everyElement({dogs}), reason: 'The other folder should keep the post');
  });

  test('Should keep a post saved when it leaves its last folder', () async {
    await saveToFolder(cats);
    await saved.removeFromFolder('post', cats);

    expect(saved.isSaved('post'), isTrue, reason: 'Only the bookmark button removes a saved post');
    expect(await folderIdsNowAndAfterRestart(), everyElement(isEmpty), reason: 'The post should now be unfiled');
  });

  test('Should forget the folders of a post no longer saved', () async {
    await saveToFolder(cats);
    await saved.deleteSavedTweet('post');
    await saved.saveTweet('post', 'dogs', {});

    expect(await folderIdsNowAndAfterRestart(), everyElement(isEmpty),
        reason: 'A post saved again should start unfiled, like any other');
  });

  test('Should keep the posts of a deleted folder in their other folders', () async {
    await saveToFolder(cats);
    await saveToFolder(dogs);
    await folders.deleteFolder(cats);
    await saved.listSavedTweets();

    expect(saved.folderIdsOf('post'), {dogs}, reason: 'Deleting a folder should only take its posts out of it');
  });

  test('Should remember a folder that is not restored yet', () async {
    await saveToFolder('restored later');

    expect(await folderIdsNowAndAfterRestart(), everyElement({'restored later'}),
        reason: 'The post should go back to its folder once restored, and a new backup should still hold the link');
  });
}
