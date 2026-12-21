import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/feed_cache.dart';

import 'open_feed.dart';

TweetChain _chain(String id) => TweetChain(id: id, tweets: const [], isPinned: false);

List<TweetChain> _chains(String prefix, int count) => List.generate(count, (i) => _chain('$prefix$i'));

TweetStatus _page(List<TweetChain> chains, {String? cursor = 'next'}) =>
    TweetStatus(chains: chains, cursorBottom: cursor, cursorTop: null);

List<String> _ids(List<CachedPage> pages) => pages.expand((page) => page.chains).map((chain) => chain.id).toList();

void main() {
  group('F18: a first page joins the cache of its chunk, which keeps about 100 posts', () {
    final cached = [CachedPage(_chains('old', 20), 'page2'), CachedPage(_chains('older', 20), 'page3')];
    List<String> idsOf(String prefix, int count) => _chains(prefix, count).map((chain) => chain.id).toList();

    test('Should add on top the new posts of a first page that reaches the cache', () {
      final merged = mergeFirstPage(cached, _page([_chain('new'), ..._chains('old', 19)]));

      expect(_ids(merged.pages), ['new', ...idsOf('old', 20), ...idsOf('older', 20)],
          reason: 'The new post goes above the posts already cached, each post once');
      expect(merged.pages.last.cursor, 'page3', reason: 'The next pages of the chunk still follow the cache');
      expect(merged.addedIds, {'new'}, reason: 'Only the post the cache did not have was added');
    });

    test('Should replace the cache with a first page that does not reach it', () {
      final merged = mergeFirstPage(cached, _page(_chains('new', 20), cursor: 'fresh'));

      expect(_ids(merged.pages), idsOf('new', 20),
          reason: 'A gap may lie between the page and the cache, so the cache starts over');
      expect(merged.pages.single.cursor, 'fresh', reason: 'The next pages follow the new page');
    });

    test('Should keep the cache when the first page brings nothing new', () {
      final merged = mergeFirstPage(cached, _page(_chains('old', 20)));

      expect(merged.pages, same(cached), reason: 'Nothing changed, so nothing should be written');
      expect(merged.addedIds, isEmpty, reason: 'No post was added');
    });

    test('Should keep the cache when the first page is empty', () {
      final merged = mergeFirstPage(cached, _page(const []));

      expect(merged.pages, same(cached), reason: 'F19: an answer without posts leaves the cache as it was');
      expect(merged.addedIds, isEmpty, reason: 'No post was added');
    });

    test('Should drop the oldest pages past 100 posts, keeping a cursor', () {
      final full = List.generate(5, (i) => CachedPage(_chains('p$i-', 20), 'after$i'));

      final merged = mergeFirstPage(full, _page([_chain('new'), ..._chains('p0-', 19)]));

      expect(_ids(merged.pages), ['new', ...List.generate(4, (i) => idsOf('p$i-', 20)).expand((ids) => ids)],
          reason: 'The newest 81 posts fit within 100, the oldest page goes');
      expect(merged.pages.last.cursor, 'after3', reason: 'The last page kept leads to the pages dropped');
    });

    test('Should stay within 100 posts after many refreshes', () {
      var pages = [CachedPage(_chains('start', 20), 'next')];
      for (var refresh = 0; refresh < 50; refresh++) {
        final latest = pages.first.chains.take(15);
        pages = mergeFirstPage(pages, _page([..._chains('r$refresh-', 5), ...latest])).pages;
      }

      expect(_ids(pages).length, lessThanOrEqualTo(maxCachedPostsPerChunk),
          reason: 'Each refresh adds posts, and the oldest should go to make room');
    });
  });

  group('F18: FeedCache.storeFirstPage()', () {
    useFreshDatabase();

    Future<List<CachedPage>> storedPages(String hash) async => readCachedPages(await Repository.readOnly(), hash);

    test('Should store a first page and announce only the posts it added', () async {
      final cache = FeedCache(Repository.writable);
      final announced = <ChunkStored>[];
      cache.stored.listen(announced.add);

      await cache.storeFirstPage('chunk', _page(_chains('a', 3)));
      await cache.storeFirstPage('chunk', _page([_chain('b'), ..._chains('a', 3)]));
      await pumpEventQueue();

      expect(_ids(await storedPages('chunk')), ['b', 'a0', 'a1', 'a2'], reason: 'The second page joined the first');
      expect(announced.map((event) => event.addedIds), [
        {'a0', 'a1', 'a2'},
        {'b'},
      ], reason: 'Each write announces the posts it added, for the new posts pill');
    });

    test('Should announce nothing when a first page brings nothing new', () async {
      final cache = FeedCache(Repository.writable);
      await cache.storeFirstPage('chunk', _page(_chains('a', 3)));
      final announced = <ChunkStored>[];
      cache.stored.listen(announced.add);

      await cache.storeFirstPage('chunk', _page(_chains('a', 3)));
      await pumpEventQueue();

      expect(announced, isEmpty, reason: 'No post was added, so the pill has nothing to count');
    });
  });

  group('F51: the next pages of a chunk come from the cache when it has them', () {
    useFreshDatabase();

    Future<List<CachedPage>> storedPages(String hash) async => readCachedPages(await Repository.readOnly(), hash);

    test('Should add a next page below the cache, and announce it as a next page', () async {
      final cache = FeedCache(Repository.writable);
      await cache.storeFirstPage('chunk', _page(_chains('a', 2), cursor: 'page2'));
      final announced = <ChunkStored>[];
      cache.stored.listen(announced.add);

      final stored = await cache.storeNextPage('chunk', 'page2', _page(_chains('b', 2), cursor: 'page3'));
      await pumpEventQueue();

      expect(stored, isTrue, reason: 'The cache still ended where the page starts');
      expect(_ids(await storedPages('chunk')), ['a0', 'a1', 'b0', 'b1'], reason: 'The page goes below the cache');
      expect((await storedPages('chunk')).last.cursor, 'page3', reason: 'The chunk goes on from the new page');
      expect(announced.single.kind, ChunkStoredKind.nextPage,
          reason: 'F44: the new posts pill does not count the pages loaded at the bottom');
    });

    test('Should mark the end of the chunk with an empty next page', () async {
      final cache = FeedCache(Repository.writable);
      await cache.storeFirstPage('chunk', _page(_chains('a', 2), cursor: 'page2'));

      await cache.storeNextPage('chunk', 'page2', _page(const []));

      expect((await storedPages('chunk')).last.cursor, isNull, reason: 'X has nothing more for this chunk');
    });

    test('Should refuse a next page once a first page replaced the cache', () async {
      final cache = FeedCache(Repository.writable);
      await cache.storeFirstPage('chunk', _page(_chains('a', 2), cursor: 'page2'));
      await cache.storeFirstPage('chunk', _page(_chains('c', 2), cursor: 'fresh'));

      final stored = await cache.storeNextPage('chunk', 'page2', _page(_chains('b', 2), cursor: 'page3'));

      expect(stored, isFalse, reason: 'The page followed a cache that is gone, so it would leave a gap');
      expect(_ids(await storedPages('chunk')), ['c0', 'c1'], reason: 'The new cache stays as it is');
    });

    test('Should read the next page from the cache', () async {
      final cache = FeedCache(Repository.writable);
      await cache.storeFirstPage('chunk', _page(_chains('a', 2), cursor: 'page2'));
      await cache.storeNextPage('chunk', 'page2', _page(_chains('b', 2), cursor: 'page3'));

      final next = await cache.cachedPageAfter('chunk', 'page2');
      final last = await cache.cachedPageAfter('chunk', 'page3');

      expect(next?.chains.map((chain) => chain.id), ['b0', 'b1'], reason: 'The page after the cursor is cached');
      expect(last, isNull, reason: 'Past the last cached page, the next one has to come from X');
    });

    test('Should read the cache of several chunks at once', () async {
      final cache = FeedCache(Repository.writable);
      await cache.storeFirstPage('one', _page(_chains('a', 2)));
      await cache.storeFirstPage('two', _page(_chains('b', 1)));

      final pages = await cache.cachedPagesByChunk(['one', 'two', 'never']);

      expect(pages.map((hash, pages) => MapEntry(hash, _ids(pages))), {
        'one': ['a0', 'a1'],
        'two': ['b0'],
      }, reason: 'Each chunk gets its own pages, and a chunk never loaded has none');
    });
  });
}
