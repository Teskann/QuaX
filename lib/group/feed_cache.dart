import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:quax/client/client.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/utils/iterables.dart';
import 'package:sqflite/sqflite.dart';

List<TweetChain> chainsFromStoredChunks(List<Map<String, Object?>> storedChunks) {
  return storedChunks
      .map((e) => jsonDecode(e['response'] as String))
      .map((e) => List.from(e))
      .expand((e) => e.map((c) => TweetChain.fromJson(c)))
      .toList();
}

List<TweetChain> sortChainsNewestFirst(List<TweetChain> chains) {
  return chains.sorted((a, b) {
    var aCreatedAt = a.tweets[0].createdAt;
    var bCreatedAt = b.tweets[0].createdAt;

    if (aCreatedAt == null || bCreatedAt == null) {
      return 0;
    }

    return bCreatedAt.compareTo(aCreatedAt);
  }).toList();
}

/// Removes from [chains] the posts listed twice, or already in [shown]. A conversation that got a reply comes again with
/// it: its other posts stay where they were.
List<TweetChain> unseenChains(Iterable<TweetChain> chains, [Iterable<TweetChain> shown = const []]) {
  final seen = <String, Set<String?>>{};
  List<TweetWithCard> takeNew(TweetChain chain) {
    final seenPosts = seen.putIfAbsent(chain.id, () => {});
    final posts = chain.tweets.where((post) => !seenPosts.contains(post.idStr)).toList();
    seenPosts.addAll(posts.map((post) => post.idStr));
    return posts;
  }

  shown.forEach(takeNew);
  return chains
      .map((chain) => TweetChain(id: chain.id, tweets: takeNew(chain), isPinned: chain.isPinned))
      .where((chain) => chain.tweets.isNotEmpty)
      .toList();
}

/// The cached pages of the chunk [hash], in their order.
Future<List<CachedPage>> readCachedPages(DatabaseExecutor database, String hash) async {
  final rows = await database.query(tableFeedGroupChunk, where: 'hash = ?', whereArgs: [hash], orderBy: 'rowid');
  return rows.map(_pageOf).toList();
}

CachedPage _pageOf(Map<String, Object?> row) =>
    CachedPage(chainsFromStoredChunks([row]), row['cursor_bottom'] as String?);

Map<String, Object?> _rowOf(String hash, CachedPage page) => {
  'hash': hash,
  'cursor_bottom': page.cursor,
  'response': jsonEncode(page.chains.map((chain) => chain.toJson()).toList()),
};

Future<String?> readFeedPosition(Database repository, String groupId) async {
  var rows = await repository.query(tableSubscriptionGroup,
      columns: ['feed_position'], where: 'id = ?', whereArgs: [groupId]);
  return rows.firstOrNull?['feed_position'] as String?;
}

Future<void> storeFeedPosition(Database repository, String groupId, String chainId) =>
    repository.update(tableSubscriptionGroup, {'feed_position': chainId}, where: 'id = ?', whereArgs: [groupId]);

/// A page of a chunk as the cache keeps it. A page without cursor ends the chunk.
class CachedPage {
  final List<TweetChain> chains;
  final String? cursor;

  const CachedPage(this.chains, this.cursor);

  /// The page X answered. An empty one has no cursor.
  CachedPage.fromResponse(TweetStatus page) : this(page.chains, page.chains.isEmpty ? null : page.cursorBottom);
}

DateTime? _timeOf(int? milliseconds) =>
    milliseconds == null ? null : DateTime.fromMillisecondsSinceEpoch(milliseconds);

String _hashIn(List<String> hashes) => 'hash IN (${List.filled(hashes.length, '?').join(', ')})';

Iterable<String> _postIdsOf(TweetChain chain) => chain.tweets.map((post) => post.idStr).nonNulls;

const maxCachedChainsPerChunk = 100;

/// Merges a first page into the cached [pages] of a chunk: on top of the cache if they share a post, in its place
/// if not. Returns [pages] itself when the first page brings nothing new.
List<CachedPage> mergeFirstPage(List<CachedPage> pages, TweetStatus firstPage) {
  final cachedIds = pages.expand((page) => page.chains).expand(_postIdsOf).toSet();
  final newIds = firstPage.chains.expand(_postIdsOf).toSet();
  if (cachedIds.containsAll(newIds)) return pages;
  if (!newIds.any(cachedIds.contains)) return [CachedPage.fromResponse(firstPage)];
  // Every post of the first page stays with its cursor, so that dropping the pages below leaves no gap
  bool isBelow(TweetChain chain) => !newIds.containsAll(_postIdsOf(chain));
  final below = pages
      .map((page) => CachedPage(page.chains.where(isBelow).toList(), page.cursor))
      .where((page) => page.chains.isNotEmpty);
  return _trimToMaxPosts([CachedPage.fromResponse(firstPage), ...below]);
}

/// Keeps the newest pages within [maxCachedChainsPerChunk] posts, and at least the first one.
List<CachedPage> _trimToMaxPosts(List<CachedPage> pages) {
  final postsUpToEachPage = pages.fold(
    <int>[],
    (totals, page) => [...totals, (totals.lastOrNull ?? 0) + page.chains.length],
  );
  final keptCount = postsUpToEachPage.where((posts) => posts <= maxCachedChainsPerChunk).length;
  return pages.take(max(keptCount, 1)).toList();
}

/// When X last answered a chunk, and when it was last asked for. A chunk without times was never asked for.
typedef RefreshTimes = ({DateTime? refreshedAt, DateTime attemptedAt});

/// Reads and writes the cached pages and the refresh times of the feed chunks. Each write is a transaction.
class FeedCache {
  final Future<Database> Function() _database;
  final _stored = StreamController<String>.broadcast();

  /// The chunks some feed is made of, null until the first purge.
  Set<String>? _liveHashes;

  FeedCache(this._database);

  /// Tells the hash of each chunk whose cache got new posts.
  Stream<String> get stored => _stored.stream;

  /// Adds a first page of X to the cache of the chunk [hash].
  Future<void> storeFirstPage(String hash, TweetStatus firstPage) async {
    final database = await _database();
    final written = await database.transaction((transaction) async {
      if (!_isLive(hash)) return false;
      final pages = await readCachedPages(transaction, hash);
      final merged = mergeFirstPage(pages, firstPage);
      if (identical(merged, pages)) return false;
      await _writePages(transaction, hash, merged);
      return true;
    });
    if (written) _stored.add(hash);
  }

  /// Adds a next page of X below the cache of the chunk [hash], unless the cache no longer ends at [cursor].
  Future<void> storeNextPage(String hash, String cursor, TweetStatus nextPage) async {
    final database = await _database();
    final written = await database.transaction((transaction) async {
      final pages = await readCachedPages(transaction, hash);
      if (!_isLive(hash) || pages.lastOrNull?.cursor != cursor) return false;
      await transaction.insert(tableFeedGroupChunk, _rowOf(hash, CachedPage.fromResponse(nextPage)));
      return true;
    });
    if (written && nextPage.chains.isNotEmpty) _stored.add(hash);
  }

  /// When X last answered each chunk, and when each was last asked for.
  Future<Map<String, RefreshTimes>> refreshTimes() async {
    final rows = await (await _database()).query(tableFeedGroupChunkRefresh);
    return {
      for (final row in rows)
        row['hash'] as String: (
          refreshedAt: _timeOf(row['refreshed_at'] as int?),
          attemptedAt: _timeOf(row['attempted_at'] as int)!,
        ),
    };
  }

  /// The chunks among [hashes] whose last answer held posts of accounts they do not search.
  Future<Set<String>> chunksWithUnrelatedPosts(Iterable<String> hashes) async {
    final hashList = hashes.toList();
    if (hashList.isEmpty) return {};
    final rows = await (await _database()).query(
      tableFeedGroupChunkRefresh,
      columns: ['hash'],
      where: '${_hashIn(hashList)} AND has_unrelated_posts = 1',
      whereArgs: hashList,
    );
    return rows.map((row) => row['hash'] as String).toSet();
  }

  /// Notes that X answered the chunk [hash] at [at].
  Future<void> recordRefreshed(String hash, DateTime at, {required bool hasUnrelatedPosts}) => _recordTimes(hash, {
    'refreshed_at': at.millisecondsSinceEpoch,
    'attempted_at': at.millisecondsSinceEpoch,
    'has_unrelated_posts': hasUnrelatedPosts ? 1 : 0,
  });

  /// Notes that the chunk [hash] was asked for at [at], and X did not answer it.
  Future<void> recordFailedAttempt(String hash, DateTime at) =>
      _recordTimes(hash, {'attempted_at': at.millisecondsSinceEpoch});

  Future<void> _recordTimes(String hash, Map<String, Object> values) async {
    final database = await _database();
    await database.transaction((transaction) async {
      if (!_isLive(hash)) return;
      // Older versions of SQLite on Android have no upsert
      final updated = await transaction.update(tableFeedGroupChunkRefresh, values, where: 'hash = ?', whereArgs: [hash]);
      if (updated == 0) {
        await transaction.insert(tableFeedGroupChunkRefresh, {'hash': hash, ...values});
      }
    });
  }

  /// The page cached after the page of the chunk [hash] that ends at [cursor], if there is one.
  Future<CachedPage?> cachedPageAfter(String hash, String cursor) async {
    final pages = await readCachedPages(await _database(), hash);
    final index = pages.indexWhere((page) => page.cursor == cursor);
    return index == -1 || index + 1 == pages.length ? null : pages[index + 1];
  }

  /// The cached pages of each of the chunks [hashes], read in one query.
  Future<Map<String, List<CachedPage>>> cachedPagesByChunk(Iterable<String> hashes) async {
    final hashList = hashes.toList();
    if (hashList.isEmpty) return {};
    final rows = await (await _database()).query(
      tableFeedGroupChunk,
      where: _hashIn(hashList),
      whereArgs: hashList,
      orderBy: 'hash, rowid',
    );
    return rows.groupBy((row) => row['hash'] as String).map((hash, rows) => MapEntry(hash, rows.map(_pageOf).toList()));
  }

  /// Deletes the cache of the chunks no feed is made of anymore, and stops storing pages for them.
  Future<void> purgeOrphans() async {
    final database = await _database();
    await database.transaction((transaction) async {
      final live = (await readSubscriptionGroups(transaction)).expand(feedChunksOf).map((chunk) => chunk.hash).toSet();
      // Set before the transaction ends, so that no write queued behind it stores a chunk being purged
      _liveHashes = live;
      for (final table in [tableFeedGroupChunk, tableFeedGroupChunkRefresh]) {
        final stored = await transaction.query(table, columns: ['hash'], distinct: true);
        // One by one, as SQLite limits the number of arguments of a query
        for (final orphan in stored.map((row) => row['hash'] as String).where((hash) => !live.contains(hash))) {
          await transaction.delete(table, where: 'hash = ?', whereArgs: [orphan]);
        }
      }
    });
  }

  bool _isLive(String hash) => _liveHashes?.contains(hash) ?? true;

  Future<void> _writePages(DatabaseExecutor database, String hash, List<CachedPage> pages) async {
    await database.delete(tableFeedGroupChunk, where: 'hash = ?', whereArgs: [hash]);
    for (final page in pages) {
      await database.insert(tableFeedGroupChunk, _rowOf(hash, page));
    }
  }
}
