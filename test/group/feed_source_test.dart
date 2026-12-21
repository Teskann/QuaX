import 'package:flutter_test/flutter_test.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_source.dart';

import '../subscriptions/fixtures.dart';
import 'open_feed.dart';

// Each list is searched on its own, so this group is made of 3 chunks
final _threeChunks = SubscriptionGroupGet(
  id: 'group',
  name: 'Group',
  icon: '',
  subscriptions: [flutterDev, followedList('dart'), followedList('flutter')],
  includeReplies: true,
  includeRetweets: true,
);

void main() {
  useFreshDatabase();

  test('F70 Should load every chunk of a feed once the limit is lifted', () {
    expect(
      loadedChunksOf(_threeChunks, limitLifted: true),
      hasLength(3),
      reason: 'The screens and the refresh load the whole feed',
    );
  });

  test('Should load only the first chunk of a feed while the limit is on', () {
    expect(loadedChunksOf(_threeChunks, limitLifted: false).map((chunk) => chunk.hash), [
      feedChunksOf(_threeChunks).first.hash,
    ], reason: 'The refresh loads only what the screens load');
  });

  test('Should give the chunks of every feed, by the id of its group', () async {
    final repository = await Repository.writable();
    await repository.insert(tableSubscription, flutterDev.toMap());
    await repository.insert(tableSubscriptionGroup, {'id': 'empty', 'name': 'Empty', 'icon': ''});

    final chunks = await readLoadedChunks(repository, limitLifted: true);

    expect(chunks.map((id, chunks) => MapEntry(id, chunks.map((chunk) => chunk.hash))), {
      '-1': [flutterDevChunk.hash],
      'empty': isEmpty,
    }, reason: 'The main feed loads its subscription, and a group without members loads nothing');
  });
}
