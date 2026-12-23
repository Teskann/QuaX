import 'package:flutter_test/flutter_test.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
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

  test('F70 Should give every chunk of a feed', () async {
    await follow(_threeChunks.subscriptions);
    final id = await createGroup('Three chunks', _threeChunks.subscriptions);

    final chunks = await readFeedChunks(await Repository.readOnly());

    expect(chunks[id], hasLength(3), reason: 'The refresh loads every chunk of a feed, no longer only the first');
  });

  test('Should give the chunks of every feed, by the id of its group', () async {
    final repository = await Repository.writable();
    await repository.insert(tableSubscription, flutterDev.toMap());
    await repository.insert(tableSubscriptionGroup, {'id': 'empty', 'name': 'Empty', 'icon': ''});

    final chunks = await readFeedChunks(repository);

    expect(chunks.map((id, chunks) => MapEntry(id, chunks.map((chunk) => chunk.hash))), {
      '-1': [flutterDevChunk.hash],
      'empty': isEmpty,
    }, reason: 'The main feed loads its subscription, and a group without members loads nothing');
  });
}
