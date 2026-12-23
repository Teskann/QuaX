import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/group_model.dart';
import 'package:sqflite/sqflite.dart';

/// The chunks of every feed, by the id of its group.
Future<Map<String, List<FeedChunk>>> readFeedChunks(DatabaseExecutor database) async => {
  for (final group in await readSubscriptionGroups(database)) group.id: feedChunksOf(group),
};
