import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/shown_feed.dart';

final _now = DateTime(2026, 12, 21, 12);

/// A post written [minutesAgo] before noon.
TweetChain _post(String id, int minutesAgo) => TweetChain(
  id: id,
  tweets: [TweetWithCard()..createdAt = _now.subtract(Duration(minutes: minutesAgo))],
  isPinned: false,
);

TweetStatus _page(List<TweetChain> chains, {String? cursor = 'next'}) =>
    TweetStatus(chains: chains, cursorBottom: cursor, cursorTop: null);

List<String> _ids(List<TweetChain> chains) => chains.map((chain) => chain.id).toList();



void main() {
  // a1 to a3 in chunk a, b2 and b10 in chunk b: a reaches back 3 minutes, b 10 minutes
  final cache = {
    'a': [
      CachedPage([_post('a1', 1), _post('a3', 3)], 'a-next'),
    ],
    'b': [
      CachedPage([_post('b2', 2), _post('b10', 10)], 'b-next'),
    ],
  };
  final built = const ShownFeed(hashes: {'a', 'b', 'never'}).rebuild(cache);

  group('F36: a feed opens on its cache', () {
    test('Should build the list from the cache, newest first', () {
      expect(_ids(built.shown), ['a1', 'b2', 'a3'], reason: 'The posts of all the chunks, by date');
    });

    test('Should count a new generation and forget the new posts at each rebuild', () {
      final rebuilt = built.rebuild(cache);

      expect(rebuilt.generation, built.generation + 1, reason: 'A next page asked before the rebuild is dropped');
    });
  });

  group('F49, F50: the list never shows a post older than the newest frontier', () {
    test('Should hold the posts older than the frontier of a chunk that still has pages', () {
      expect(_ids(built.held), [
        'b10',
      ], reason: 'Chunk a may still hold posts between 3 and 10 minutes ago, so b10 waits');
    });

    test('Should leave a chunk never loaded out of the frontier', () {
      expect(built.positions.keys, unorderedEquals(['a', 'b']), reason: 'The chunk never loaded has no position');
      expect(built.nextPageChunk, 'a', reason: 'F50: the next page is that of the chunk with the newest frontier');
    });

    test('Should leave a chunk at its end out of the frontier', () {
      final ended = {
        ...cache,
        'a': [
          CachedPage([_post('a1', 1), _post('a3', 3)], null),
        ],
      };

      final feed = const ShownFeed(hashes: {'a', 'b'}).rebuild(ended);

      expect(_ids(feed.shown), ['a1', 'b2', 'a3', 'b10'], reason: 'Chunk a has no more pages, so it blocks no one');
      expect(feed.nextPageChunk, 'b', reason: 'Only b has a next page');
    });

    test('Should show the held posts once a next page reaches below them', () {
      final next = built.applyNextPage('a', _page([_post('a5', 5), _post('a12', 12)]), askedAt: built.generation);

      expect(_ids(next.shown), [
        'a1',
        'b2',
        'a3',
        'a5',
        'b10',
      ], reason: 'Chunk a now reaches back 12 minutes, so b10 shows, under the posts already listed');
      expect(_ids(next.held), ['a12'], reason: 'Chunk b only reaches back 10 minutes');
    });

    test('Should have no next page once every chunk reached its end', () {
      final feed = built
          .applyNextPage('a', _page(const []), askedAt: built.generation)
          .applyNextPage('b', _page(const []), askedAt: built.generation);

      expect(feed.hasMore, isFalse, reason: 'An empty page ends its chunk, whatever cursor X sent');
      expect(_ids(feed.held), isEmpty, reason: 'Nothing holds the posts back anymore');
    });
  });

  group('F53: the list keeps its own next pages', () {
    test('Should drop a next page asked before a rebuild', () {
      final rebuilt = built.rebuild(cache);

      final next = rebuilt.applyNextPage('a', _page([_post('a5', 5)]), askedAt: built.generation);

      expect(_ids(next.shown), _ids(rebuilt.shown), reason: 'F53: the page goes to the cache, not to the new list');
    });
  });

  group('F41: the list does not change when the chunks of the feed change', () {
    test('Should keep the posts of a chunk gone, and take a new chunk as never loaded', () {
      final changed = built.withChunks({'a', 'c'});

      expect(_ids(changed.shown), _ids(built.shown), reason: 'The list on screen stays as it is');
      expect(changed.positions.keys, ['a'], reason: 'Chunk b is gone, and c was never loaded');
      expect(
        changed.rebuild(cache).shown.map((chain) => chain.id),
        isNot(contains('b2')),
        reason: 'The next rebuild uses the chunks of the feed now',
      );
    });
  });

  test('Should never hold a post without date', () {
    final undated = TweetChain(id: 'undated', tweets: [TweetWithCard()], isPinned: false);
    final feed = const ShownFeed(hashes: {'a', 'b'}).rebuild({
      ...cache,
      'b': [
        CachedPage([_post('b2', 2), undated, _post('b10', 10)], 'b-next'),
      ],
    });

    expect(_ids(feed.shown), contains('undated'), reason: 'Its place is unknown, so it shows');
    expect(feed.nextPageChunk, 'a', reason: 'It does not move the frontier');
  });

  test('F41 Should show the posts a chunk gone held back', () {
    final changed = built.withChunks({'b'});

    expect(_ids(changed.shown), [
      'a1',
      'b2',
      'a3',
      'b10',
    ], reason: 'Chunk a set the frontier; without it, b10 shows under the posts already listed');
  });
}
