import 'package:flutter_test/flutter_test.dart';
import 'package:pref/pref.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunks_changed.dart';
import 'package:quax/group/group_model.dart';

import 'open_feed.dart';

Future<List<String>> _hashesIn(String table) async =>
    (await (await Repository.readOnly()).query(table)).map((e) => e['hash'] as String).toList();

TweetStatus _page(String id) => TweetStatus(
  chains: [
    TweetChain(id: id, tweets: [TweetWithCard()..idStr = id], isPinned: false),
  ],
  cursorBottom: 'next',
  cursorTop: null,
);

void main() {
  useFreshDatabase();

  Future<String> mainFeedChunk() async {
    final repository = await Repository.writable();
    await repository.insert(tableSubscription, flutterDev.toMap());
    return feedChunksOf(await readSubscriptionGroup(repository, '-1')).single.hash;
  }

  group('F41: the cache of the chunks no feed is made of anymore is deleted', () {
    test('Should drop only the cache of the chunks no feed is made of anymore', () async {
      final mainFeed = await mainFeedChunk();
      final repository = await Repository.writable();
      for (final hash in [mainFeed, 'unsubscribed']) {
        await repository.insert(tableFeedGroupChunk, {'hash': hash, 'response': '[]'});
        await repository.insert(tableFeedGroupChunkRefresh, {'hash': hash, 'attempted_at': 0});
      }

      await FeedCache(Repository.writable).purgeOrphans();

      expect(await _hashesIn(tableFeedGroupChunk), [mainFeed],
          reason: 'The main feed keeps its cache, while a chunk of accounts no longer followed together is dropped');
      expect(await _hashesIn(tableFeedGroupChunkRefresh), [mainFeed],
          reason: 'The refresh times of a chunk no feed is made of anymore go too');
    });

    test('Should store nothing for a chunk no feed is made of anymore', () async {
      final mainFeed = await mainFeedChunk();
      final cache = FeedCache(Repository.writable);
      await cache.purgeOrphans();

      await cache.storeFirstPage('unsubscribed', _page('late'));
      await cache.storeFirstPage(mainFeed, _page('kept'));

      expect(await _hashesIn(tableFeedGroupChunk), [mainFeed],
          reason: 'An answer that arrives after its chunk left every feed would never be purged');
    });

    List<void> changesTold() {
      final changes = <void>[];
      final subscription = FeedChunksChanged.changes.listen(changes.add);
      addTearDown(subscription.cancel);
      return changes;
    }

    test('Should tell that the chunks changed when the groups reload', () async {
      final changes = changesTold();

      await GroupsModel(PrefServiceCache()).reloadGroups();
      await pumpEventQueue();

      expect(changes, isNotEmpty, reason: 'A group may have new members, so its chunks may have changed');
    });

    test('Should tell once the changes made in the same moment', () async {
      final changes = changesTold();

      FeedChunksChanged.emit();
      FeedChunksChanged.emit();
      FeedChunksChanged.emit();
      await pumpEventQueue();

      expect(changes, hasLength(1), reason: 'Saving a group reloads several lists, and the cache is purged once');
    });
  });
}
