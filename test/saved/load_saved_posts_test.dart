import 'package:flutter_test/flutter_test.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/main.dart';

import '../group/open_feed.dart';
import 'package:quax/saved/saved_tweet_model.dart';

void main() {
  useFreshDatabase();

  test('Should know at launch the posts saved and liked before, without opening the saved page', () async {
    final database = await Repository.writable();
    await database.insert(tableSavedTweet, {'id': 'saved', 'user_id': 'dogs', 'content': '{}'});
    await database.insert(tableLikedTweet, {'id': 'liked', 'user_id': 'dogs', 'content': '{}'});

    final posts = loadSavedPosts();
    await Future.wait([
      posts.saved.selectState.next(),
      posts.liked.selectState.next(),
    ]).timeout(const Duration(seconds: 5), onTimeout: () => []);

    expect(posts.saved.isSaved('saved'), isTrue, reason: 'Saving the post again would fail, as it is already stored');
    expect(posts.liked.isLiked('liked'), isTrue, reason: 'Liking the post again would change the date it was liked');
  });

  test('Should keep the posts saved before when one is saved during the load', () async {
    final database = await Repository.writable();
    await database.insert(tableSavedTweet, {'id': 'before', 'user_id': 'dogs', 'content': '{}'});

    final saved = SavedTweetModel();
    final load = saved.listSavedTweets();
    await saved.saveTweet('new', 'dogs', {});
    await load;

    expect(saved.state.map((post) => post.id), unorderedEquals(['before', 'new']),
        reason: 'Saving a post should not make the others look unsaved');
  });
}
