import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/feed_cache.dart';

import 'open_feed.dart';

TweetChain _chain(String id, [List<String>? posts]) => TweetChain(
  id: id,
  tweets: [for (final post in posts ?? [id]) TweetWithCard()..idStr = post],
  isPinned: false,
);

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

      expect(_ids(merged), ['new', ...idsOf('old', 20), ...idsOf('older', 20)],
          reason: 'The new post goes above the posts already cached, each post once');
      expect(merged.last.cursor, 'page3', reason: 'The next pages of the chunk still follow the cache');
    });

    test('Should replace the cache with a first page that does not reach it', () {
      final merged = mergeFirstPage(cached, _page(_chains('new', 20), cursor: 'fresh'));

      expect(_ids(merged), idsOf('new', 20),
          reason: 'A gap may lie between the page and the cache, so the cache starts over');
      expect(merged.single.cursor, 'fresh', reason: 'The next pages follow the new page');
    });

    test('Should add a reply to a conversation already cached', () {
      final merged = mergeFirstPage(cached, _page([_chain('old3', ['reply']), ..._chains('old', 19)]));

      expect(merged.first.chains.first.tweets.map((post) => post.idStr), ['reply'],
          reason: 'X sent the new reply of a conversation the cache knows');
      expect(merged.last.cursor, 'page3', reason: 'The page reaches the cache, which stays below');
    });

    test('Should replace the cache when the page only shares a conversation with it, not a post', () {
      final merged = mergeFirstPage(cached, _page([..._chains('new', 19), _chain('old3', ['reply'])], cursor: 'fresh'));

      expect(merged.single.cursor, 'fresh', reason: 'Posts may lie between the reply and the cache');
    });

    test('Should keep the cache when the first page brings nothing new', () {
      final merged = mergeFirstPage(cached, _page(_chains('old', 20)));

      expect(merged, same(cached), reason: 'Nothing changed, so nothing should be written');
    });

    test('Should keep the cache when the first page is empty', () {
      final merged = mergeFirstPage(cached, _page(const []));

      expect(merged, same(cached), reason: 'F19: an answer without posts leaves the cache as it was');
    });

    test('Should drop the oldest pages past 100 posts, keeping a cursor', () {
      final full = List.generate(5, (i) => CachedPage(_chains('p$i-', 20), 'after$i'));

      final merged = mergeFirstPage(full, _page([_chain('new'), ..._chains('p0-', 19)]));

      expect(_ids(merged), ['new', ...List.generate(4, (i) => idsOf('p$i-', 20)).expand((ids) => ids)],
          reason: 'The newest 81 posts fit within 100, the oldest page goes');
      expect(merged.last.cursor, 'after3', reason: 'The last page kept leads to the pages dropped');
    });

    test('Should leave no gap between the posts kept and the next page, whatever the refreshes', () {
      for (final newPosts in [1, 3, 5, 10]) {
        // The posts are numbered from the oldest, and a page ending at post n has n for cursor
        TweetStatus pageFrom(int newest) =>
            _page(List.generate(20, (i) => _chain('${newest - i}')), cursor: '${newest - 19}');
        var newest = 1000;
        var pages = mergeFirstPage(const [], pageFrom(newest));
        for (var refresh = 0; refresh < 60; refresh++) {
          newest += newPosts;
          pages = mergeFirstPage(pages, pageFrom(newest));

          final oldest = int.parse(pages.last.cursor!);
          expect(_ids(pages).map(int.parse), List.generate(newest - oldest + 1, (i) => newest - i),
              reason: 'With $newPosts new posts per refresh, each post down to the cursor should be kept once');
        }
      }
    });

    test('Should stay within 100 posts after many refreshes', () {
      var pages = [CachedPage(_chains('start', 20), 'next')];
      for (var refresh = 0; refresh < 50; refresh++) {
        final latest = pages.first.chains.take(15);
        pages = mergeFirstPage(pages, _page([..._chains('r$refresh-', 5), ...latest]));
      }

      expect(_ids(pages).length, lessThanOrEqualTo(maxCachedChainsPerChunk),
          reason: 'Each refresh adds posts, and the oldest should go to make room');
    });
  });

  group('F18: FeedCache.storeFirstPage()', () {
    useFreshDatabase();

    Future<List<CachedPage>> storedPages(String hash) async => readCachedPages(await Repository.readOnly(), hash);

    test('Should store a first page and tell its chunk', () async {
      final cache = FeedCache(Repository.writable);
      final announced = <String>[];
      cache.stored.listen(announced.add);

      await cache.storeFirstPage('chunk', _page(_chains('a', 3)));
      await cache.storeFirstPage('chunk', _page([_chain('b'), ..._chains('a', 3)]));
      await pumpEventQueue();

      expect(_ids(await storedPages('chunk')), ['b', 'a0', 'a1', 'a2'], reason: 'The second page joined the first');
      expect(announced, ['chunk', 'chunk'], reason: 'Each write tells its chunk, for an empty list to fill itself');
    });

    test('Should announce nothing when a first page brings nothing new', () async {
      final cache = FeedCache(Repository.writable);
      await cache.storeFirstPage('chunk', _page(_chains('a', 3)));
      final announced = <String>[];
      cache.stored.listen(announced.add);

      await cache.storeFirstPage('chunk', _page(_chains('a', 3)));
      await pumpEventQueue();

      expect(announced, isEmpty, reason: 'No post was added, so no list has to change');
    });
  });

  group('F51: the next pages of a chunk come from the cache when it has them', () {
    useFreshDatabase();

    Future<List<CachedPage>> storedPages(String hash) async => readCachedPages(await Repository.readOnly(), hash);

    test('Should add a next page below the cache, and tell its chunk', () async {
      final cache = FeedCache(Repository.writable);
      await cache.storeFirstPage('chunk', _page(_chains('a', 2), cursor: 'page2'));
      final announced = <String>[];
      cache.stored.listen(announced.add);

      await cache.storeNextPage('chunk', 'page2', _page(_chains('b', 2), cursor: 'page3'));
      await pumpEventQueue();

      expect(_ids(await storedPages('chunk')), ['a0', 'a1', 'b0', 'b1'], reason: 'The page goes below the cache');
      expect((await storedPages('chunk')).last.cursor, 'page3', reason: 'The chunk goes on from the new page');
      expect(announced, ['chunk'], reason: 'An empty list of another feed fills itself');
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

      await cache.storeNextPage('chunk', 'page2', _page(_chains('b', 2), cursor: 'page3'));

      expect(_ids(await storedPages('chunk')), ['c0', 'c1'], reason: 'The page followed a cache that is gone, so it would leave a gap');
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

  group('F19, F20, F68: the cache keeps when each chunk was refreshed and tried', () {
    useFreshDatabase();

    final morning = DateTime(2026, 12, 21, 9);
    final noon = DateTime(2026, 12, 21, 12);

    test('Should keep when X last answered a chunk', () async {
      final cache = FeedCache(Repository.writable);

      await cache.recordRefreshed('chunk', morning, hasUnrelatedPosts: false);

      expect(await cache.refreshTimes(), {
        'chunk': (refreshedAt: morning, attemptedAt: morning),
      }, reason: 'An answer, with or without posts, counts as a refresh and as an attempt');
    });

    test('Should keep when a chunk was last tried, apart from its last refresh', () async {
      final cache = FeedCache(Repository.writable);
      await cache.recordRefreshed('chunk', morning, hasUnrelatedPosts: false);

      await cache.recordFailedAttempt('chunk', noon);

      expect(await cache.refreshTimes(), {
        'chunk': (refreshedAt: morning, attemptedAt: noon),
      }, reason: 'A chunk in error waits like one just refreshed, and still knows when it last loaded');
    });

    test('Should keep a failed attempt of a chunk never loaded', () async {
      final cache = FeedCache(Repository.writable);

      await cache.recordFailedAttempt('chunk', noon);

      expect(await cache.refreshTimes(), {
        'chunk': (refreshedAt: null, attemptedAt: noon),
      }, reason: 'The chunk was tried, but X never answered it');
    });

    test('Should keep whether the last answer held unrelated posts', () async {
      final cache = FeedCache(Repository.writable);
      await cache.recordRefreshed('chunk', morning, hasUnrelatedPosts: false);

      await cache.recordRefreshed('chunk', noon, hasUnrelatedPosts: true);
      await cache.recordFailedAttempt('chunk', noon);

      final rows = await (await Repository.readOnly()).query(tableFeedGroupChunkRefresh);
      expect(rows.single['has_unrelated_posts'], 1,
          reason: 'Only the last answer counts, and a failed attempt leaves it as it was');
    });

    test('Should keep no time for a chunk no feed is made of anymore', () async {
      final cache = FeedCache(Repository.writable);
      await cache.purgeOrphans();

      await cache.recordRefreshed('unsubscribed', noon, hasUnrelatedPosts: false);
      await cache.recordFailedAttempt('unsubscribed', noon);

      expect(await cache.refreshTimes(), isEmpty, reason: 'An answer that comes after its chunk left every feed');
    });
  });

  group('F68: the chunks that got posts of other accounts', () {
    useFreshDatabase();

    test('Should tell the chunks whose last answer held posts of other accounts', () async {
      final cache = FeedCache(Repository.writable);
      await cache.recordRefreshed('a', DateTime(2026), hasUnrelatedPosts: true);
      await cache.recordRefreshed('b', DateTime(2026), hasUnrelatedPosts: false);

      expect(await cache.chunksWithUnrelatedPosts(['a', 'b']), {'a'}, reason: 'Only a got posts of other accounts');
      expect(await cache.chunksWithUnrelatedPosts(['b']), isEmpty, reason: 'b got only posts of its accounts');
      expect(await cache.chunksWithUnrelatedPosts([]), isEmpty, reason: 'No chunk, no query');
    });
  });
}
