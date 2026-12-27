import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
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

typedef _Row = Map<String, Object?>;

/// The cached pages of the chunk [hash], in their order.
Future<List<CachedPage>> readCachedPages(DatabaseExecutor database, String hash) async =>
    _pagesOf(await _readRows(database, hash));

Future<List<_Row>> _readRows(DatabaseExecutor database, String hash) async =>
    _copyOf(await database.query(tableFeedGroupChunk, where: 'hash = ?', whereArgs: [hash], orderBy: 'rowid'));

/// The rows as plain maps, which can be sent to an isolate.
List<_Row> _copyOf(List<_Row> rows) => rows.map(Map.of).toList();

/// Reads the posts in an isolate: a whole feed takes long enough to freeze the screen.
Future<List<CachedPage>> _pagesOf(List<_Row> rows) => Isolate.run(() => rows.map(_pageOf).toList());

Future<Map<String, List<CachedPage>>> _pagesByChunk(List<_Row> rows) => Isolate.run(
  () => rows
      .groupBy((row) => row['hash'] as String)
      .map((hash, rows) => MapEntry(hash, rows.map(_pageOf).toList())),
);

/// The rows of the chunk [hash] once [firstPage] is merged into them, or null when it brings nothing new.
Future<List<_Row>?> _mergeIntoRows(String hash, List<_Row> rows, TweetStatus firstPage) => Isolate.run(() {
  final pages = rows.map(_pageOf).toList();
  final merged = mergeFirstPage(pages, firstPage);
  return identical(merged, pages) ? null : merged.map((page) => _rowOf(hash, page)).toList();
});

CachedPage _pageOf(_Row row) =>
    CachedPage(chainsFromStoredChunks([row]), row['cursor_bottom'] as String?);

_Row _rowOf(String hash, CachedPage page) => {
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
      final merged = await _mergeIntoRows(hash, await _readRows(transaction, hash), firstPage);
      if (merged == null) return false;
      await _writeRows(transaction, hash, merged);
      return true;
    });
    if (written) _stored.add(hash);
  }

  /// Adds a next page of X below the cache of the chunk [hash], unless the cache no longer ends at [cursor].
  Future<void> storeNextPage(String hash, String cursor, TweetStatus nextPage) async {
    final database = await _database();
    final written = await database.transaction((transaction) async {
      if (!_isLive(hash) || await _lastCursor(transaction, hash) != cursor) return false;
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
    final rows = await _readRows(await _database(), hash);
    final next = rows.skipWhile((row) => row['cursor_bottom'] != cursor).skip(1).firstOrNull;
    return next == null ? null : (await _pagesOf([next])).single;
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
    return _pagesByChunk(_copyOf(rows));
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

  Future<String?> _lastCursor(DatabaseExecutor database, String hash) async {
    final rows = await database.query(
      tableFeedGroupChunk,
      columns: ['cursor_bottom'],
      where: 'hash = ?',
      whereArgs: [hash],
      orderBy: 'rowid DESC',
      limit: 1,
    );
    return rows.firstOrNull?['cursor_bottom'] as String?;
  }

  Future<void> _writeRows(DatabaseExecutor database, String hash, List<_Row> rows) async {
    await database.delete(tableFeedGroupChunk, where: 'hash = ?', whereArgs: [hash]);
    for (final row in rows) {
      await database.insert(tableFeedGroupChunk, row);
    }
  }
}
