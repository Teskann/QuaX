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

/// Removes the duplicates and the chains already in [shown].
List<TweetChain> unseenChains(Iterable<TweetChain> chains, [Iterable<TweetChain> shown = const []]) {
  var seen = shown.map((e) => e.id).toSet();
  return chains.where((c) => seen.add(c.id)).toList();
}

Future<List<TweetChain>> readStoredChains(Database repository, String hash) async =>
    (await readCachedPages(repository, hash)).expand((page) => page.chains).toList();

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

/// Returns the cursor of the last page stored for this chunk.
Future<String?> readChunkCursor(Database repository, String hash) async {
  var rows = await repository.query(tableFeedGroupChunk,
      columns: ['cursor_bottom'], where: 'hash = ?', whereArgs: [hash], orderBy: 'rowid DESC', limit: 1);
  return rows.firstOrNull?['cursor_bottom'] as String?;
}

Future<void> storeChunkPage(Database repository, String hash, TweetStatus page, {required bool firstPage}) async {
  if (firstPage) {
    await repository.delete(tableFeedGroupChunk, where: 'hash = ?', whereArgs: [hash]);
  }
  await repository.insert(tableFeedGroupChunk, _rowOf(hash, CachedPage.fromResponse(page)));
}

/// Returns null when no chunk has a next page.
String? feedCursorOf(Iterable<String?> chunkCursors) {
  var cursor = chunkCursors.nonNulls.join(' ');
  return cursor.isEmpty ? null : cursor;
}

/// Cached tweets for the given chunk [hashes], newest first.
Future<List<TweetChain>> readCachedChainsForHashes(Database repository, Iterable<String> hashes) async {
  var chains = <TweetChain>[];
  for (var hash in hashes) {
    chains.addAll(await readStoredChains(repository, hash));
  }
  return sortChainsNewestFirst(unseenChains(chains));
}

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

String _hashIn(List<String> hashes) => 'hash IN (${List.filled(hashes.length, '?').join(', ')})';

Set<String> _idsOf(List<CachedPage> pages) => pages.expand((page) => page.chains).map((chain) => chain.id).toSet();

/// The pages of a chunk once a first page is merged in, and the ids of the posts it added.
typedef MergedChunk = ({List<CachedPage> pages, Set<String> addedIds});

const maxCachedPostsPerChunk = 100;

/// Merges a first page into the cached [pages] of a chunk: on top of the cache if they share a post, in its place
/// if not.
MergedChunk mergeFirstPage(List<CachedPage> pages, TweetStatus firstPage) {
  final cachedIds = _idsOf(pages);
  final newChains = firstPage.chains.where((chain) => !cachedIds.contains(chain.id)).toList();
  if (newChains.isEmpty) {
    return (pages: pages, addedIds: const {});
  }
  final addedIds = newChains.map((chain) => chain.id).toSet();
  final sharesAPost = newChains.length < firstPage.chains.length;
  if (!sharesAPost) {
    return (pages: [CachedPage.fromResponse(firstPage)], addedIds: addedIds);
  }
  // Only the cursor of the last page is ever followed
  final merged = [CachedPage(newChains, firstPage.cursorBottom), ...pages];
  return (pages: _trimToMaxPosts(merged), addedIds: addedIds);
}

/// Keeps the newest pages within [maxCachedPostsPerChunk] posts, and at least the first one.
List<CachedPage> _trimToMaxPosts(List<CachedPage> pages) {
  final postsUpToEachPage = pages.fold(
    <int>[],
    (totals, page) => [...totals, (totals.lastOrNull ?? 0) + page.chains.length],
  );
  final keptCount = postsUpToEachPage.where((posts) => posts <= maxCachedPostsPerChunk).length;
  return pages.take(max(keptCount, 1)).toList();
}

/// The posts a write added to the cache of a chunk.
class ChunkStored {
  final String hash;
  final Set<String> addedIds;
  final ChunkStoredKind kind;

  const ChunkStored(this.hash, this.addedIds, this.kind);
}

enum ChunkStoredKind { firstPage, nextPage }

/// Reads and writes the cached pages of the feed chunks. Each write is a transaction, and is announced on [stored].
class FeedCache {
  final Future<Database> Function() _database;
  final _stored = StreamController<ChunkStored>.broadcast();

  /// The chunks some feed is made of, null until the first purge.
  Set<String>? _liveHashes;

  FeedCache(this._database);

  Stream<ChunkStored> get stored => _stored.stream;

  /// Adds a first page of X to the cache of the chunk [hash].
  Future<void> storeFirstPage(String hash, TweetStatus firstPage) async {
    final database = await _database();
    final addedIds = await database.transaction((transaction) async {
      if (!_isLive(hash)) return const <String>{};
      final merged = mergeFirstPage(await readCachedPages(transaction, hash), firstPage);
      if (merged.addedIds.isNotEmpty) {
        await _writePages(transaction, hash, merged.pages);
      }
      return merged.addedIds;
    });
    if (addedIds.isNotEmpty) {
      _stored.add(ChunkStored(hash, addedIds, ChunkStoredKind.firstPage));
    }
  }

  /// Adds a next page of X below the cache of the chunk [hash], unless the cache no longer ends at [cursor]. Returns
  /// whether it did.
  Future<bool> storeNextPage(String hash, String cursor, TweetStatus nextPage) async {
    final database = await _database();
    final addedIds = await database.transaction((transaction) async {
      final pages = await readCachedPages(transaction, hash);
      if (!_isLive(hash) || pages.lastOrNull?.cursor != cursor) return null;
      await transaction.insert(tableFeedGroupChunk, _rowOf(hash, CachedPage.fromResponse(nextPage)));
      final cachedIds = _idsOf(pages);
      return nextPage.chains.map((chain) => chain.id).where((id) => !cachedIds.contains(id)).toSet();
    });
    if (addedIds == null) return false;
    if (addedIds.isNotEmpty) {
      _stored.add(ChunkStored(hash, addedIds, ChunkStoredKind.nextPage));
    }
    return true;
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
      final ids = (await transaction.query(tableSubscriptionGroup, columns: ['id'])).map((row) => row['id'] as String);
      final groups = [for (final id in ids) await readSubscriptionGroup(transaction, id)];
      final live = groups.expand(feedChunksOf).map((chunk) => chunk.hash).toSet();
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
