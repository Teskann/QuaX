import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_limit.dart';
import 'package:quax/group/group_model.dart';
import 'package:sqflite/sqflite.dart';

/// The chunks of [group] that its screen and the background refresh load.
List<FeedChunk> loadedChunksOf(SubscriptionGroupGet group, {required bool limitLifted}) =>
    limitChunks(feedChunksOf(group), lifted: limitLifted);

/// The chunks each feed loads, by the id of its group.
Future<Map<String, List<FeedChunk>>> readLoadedChunks(DatabaseExecutor database, {required bool limitLifted}) async => {
  for (final group in await readSubscriptionGroups(database)) group.id: loadedChunksOf(group, limitLifted: limitLifted),
};
