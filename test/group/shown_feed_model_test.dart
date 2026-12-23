import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:quax/user.dart';

import '../fixtures.dart';
import '../helpers/regulated_fetch.dart';
import '../subscriptions/fixtures.dart';

final _chunk = SharedSearchFeedChunk([account('a')], includeReplies: true, includeRetweets: true);
final _now = DateTime(2026, 12, 21, 12);

TweetChain _post(String id, int minutesAgo) => TweetChain(
  id: id,
  tweets: [TweetWithCard()..createdAt = _now.subtract(Duration(minutes: minutesAgo))],
  isPinned: false,
);

/// A cache whose reads the test answers, and whose writes it tells.
class _Cache extends Fake implements FeedCache {
  final storedEvents = StreamController<String>.broadcast(sync: true);
  Map<String, List<CachedPage>> pages;
  // The pages stored below the cache after the list was built, by chunk and cursor
  Map<(String, String), CachedPage> nextPages = {};
  Completer<void>? readHeld;
  Completer<void>? nextPageHeld;
  Object? readError;
  final List<String> nextPagesStored = [];

  _Cache(this.pages);

  @override
  Stream<String> get stored => storedEvents.stream;

  @override
  Future<Map<String, List<CachedPage>>> cachedPagesByChunk(Iterable<String> hashes) async {
    // What the read sees is the cache when it starts
    final snapshot = pages;
    await readHeld?.future;
    final error = readError;
    readError = null;
    if (error != null) throw error;
    return snapshot;
  }

  Set<String> unrelated = {};

  @override
  Future<Set<String>> chunksWithUnrelatedPosts(Iterable<String> hashes) async => unrelated;

  @override
  Future<CachedPage?> cachedPageAfter(String hash, String cursor) async {
    await nextPageHeld?.future;
    return nextPages[(hash, cursor)];
  }

  @override
  Future<void> storeNextPage(String hash, String cursor, TweetStatus nextPage) async {
    nextPagesStored.add(cursor);
  }
}

Future<ShownFeedModel> _open(
  _Cache cache, {
  List<UserWithExtra>? authors,
  List<Uri>? sent,
  List<FeedChunk>? chunks,
  int status = 200,
  List<int>? statuses,
}) async {
  final model = ShownFeedModel(
    cache: cache,
    chunks: chunks ?? [_chunk],
    onAuthors: (found) => authors?.addAll(found),
    send: (uri) async {
      sent?.add(uri);
      return checkStatusCode(
        xResponse(
          statuses == null || statuses.isEmpty ? status : statuses.removeAt(0),
          body: jsonEncode(fixture('SearchTimeline', 'flutter-or-dart-from-flutterdev', unstable: true).body),
        ),
      );
    },
  );
  await model.open();
  return model;
}

void main() {
  test('F36 Should open on the cache, without any request', () async {
    final sent = <Uri>[];
    final model = await _open(
      _Cache({
        _chunk.hash: [
          CachedPage([_post('a1', 1)], 'next'),
        ],
      }),
      sent: sent,
    );

    expect(model.feed.shown.map((chain) => chain.id), ['a1'], reason: 'The cache shows at once');
    expect(sent, isEmpty, reason: 'Opening a feed asks X nothing');
  });

  test('F43 Should build an empty list again as soon as its chunks get posts', () async {
    final cache = _Cache({});
    final model = await _open(cache);
    expect(model.feed.shown, isEmpty, reason: 'Nothing is cached yet');

    cache.pages = {
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'next'),
      ],
    };
    cache.storedEvents.add(_chunk.hash);
    await Future<void>.delayed(Duration.zero);

    expect(model.feed.shown.map((chain) => chain.id), ['a1'], reason: 'The list fills itself');
  });

  test('F51 Should take the next page from the cache when it holds it', () async {
    final sent = <Uri>[];
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    });
    final model = await _open(cache, sent: sent);
    cache.nextPages = {
      (_chunk.hash, 'page2'): CachedPage([_post('a5', 5)], null),
    };

    await model.loadMore();

    expect(sent, isEmpty, reason: 'Another view stored the page already');
    expect(model.feed.shown.map((chain) => chain.id), ['a1', 'a5'], reason: 'The cached page shows');
  });

  test('Should go on loading while a page only brings held posts', () async {
    final other = SharedSearchFeedChunk([account('b')], includeReplies: true, includeRetweets: true);
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'a2'),
      ],
      other.hash: [
        CachedPage([_post('b1', 1)], 'b2'),
      ],
    });
    final model = await _open(cache, chunks: [_chunk, other]);
    cache.nextPages = {
      (_chunk.hash, 'a2'): CachedPage([_post('a7', 7)], 'a3'),
      (other.hash, 'b2'): CachedPage([_post('b9', 9)], null),
    };

    await model.loadMore();

    expect(model.feed.shown.map((chain) => chain.id), [
      'a1',
      'b1',
      'a7',
    ], reason: 'The first page loaded only brought a held post, so the loading went on to the other chunk');
  });

  test('F69 Should ask X a next page it does not hold, store it and refresh its authors', () async {
    final sent = <Uri>[];
    final authors = <UserWithExtra>[];
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    });
    final model = await _open(cache, sent: sent, authors: authors);

    await model.loadMore();

    expect(sent, hasLength(1), reason: 'One request, for the chunk that sets the frontier');
    expect(cache.nextPagesStored, ['page2'], reason: 'The page goes to the cache below the page it follows');
    expect(authors, isNotEmpty, reason: 'The subscriptions follow the names and pictures of their posts');
  });

  test('Should stop telling anything once destroyed', () async {
    final cache = _Cache({});
    final model = await _open(cache);
    final before = model.state;

    await model.destroy();
    cache.storedEvents.add(_chunk.hash);

    expect(model.state, same(before), reason: 'A list left for good no longer listens to the cache');
  });

  test('F40 Should keep the list of a feed while its page is there', () {
    final holder = ShownFeedHolder();
    final first = holder.open(() => ShownFeedModel(cache: _Cache({}), chunks: [_chunk], onAuthors: (_) {}));

    expect(holder.open(() => throw StateError('already made')), same(first), reason: 'Coming back to a tab finds its list');
  });

  test('F43 Should not rebuild a list that holds posts', () async {
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'next'),
      ],
    });
    final model = await _open(cache);
    cache.pages = {
      _chunk.hash: [
        CachedPage([_post('a0', 0), _post('a1', 1)], 'next'),
      ],
    };

    cache.storedEvents.add(_chunk.hash);
    await Future<void>.delayed(Duration.zero);

    expect(model.feed.shown.map((chain) => chain.id), [
      'a1',
    ], reason: 'A list with posts is not rebuilt behind the user');
  });

  test('Should keep only the latest of two rebuilds asked together', () async {
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'next'),
      ],
    });
    final model = await _open(cache);
    cache.readHeld = Completer();

    final first = model.rebuild();
    final second = model.rebuild();
    cache.readHeld!.complete();
    await Future.wait([first, second]);

    expect(model.feed.generation, 2, reason: 'Opening built the list once, and only the latest rebuild shows');
  });

  test('Should still follow the cache after a read of it failed', () async {
    final cache = _Cache({});
    final model = await _open(cache);
    cache.readError = StateError('The database is busy');

    await expectLater(model.rebuild(), throwsStateError, reason: 'The caller learns the read failed');
    cache.readError = null;
    cache.pages = {
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'next'),
      ],
    };
    cache.storedEvents.add(_chunk.hash);
    await Future<void>.delayed(Duration.zero);

    expect(model.feed.shown, hasLength(1), reason: 'The empty list still fills itself');
  });

  test('F54 Should keep the error at the bottom of the list while the refresh writes', () async {
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    });
    final model = await _open(cache, status: 503);

    await model.loadMore();
    cache.storedEvents.add(_chunk.hash);

    expect(model.state.bottomError, isA<HttpException>(), reason: 'The card with Retry stays until the user retries');
  });
  test('Should keep loading at the bottom while the refresh writes', () async {
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    })..nextPageHeld = Completer();
    final model = await _open(cache);

    final loading = model.loadMore();
    await Future<void>.delayed(Duration.zero);
    cache.storedEvents.add(_chunk.hash);

    expect(model.state.loadingMore, isTrue, reason: 'The bottom spinner stays until the page is in');
    cache.nextPageHeld!.complete();
    await loading;
    expect(model.state.loadingMore, isFalse, reason: 'The page is in');
  });

  test('F54 Should drop the error at the bottom once a retry loads', () async {
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    });
    final model = await _open(cache, statuses: [503]);
    await model.loadMore();
    expect(model.state.bottomError, isA<HttpException>(), reason: 'X answered an error');

    await model.loadMore();

    expect(model.state.bottomError, isNull, reason: 'A retry that loads removes the card');
  });

  test('F50 Should send one request when the bottom is reached twice', () async {
    final sent = <Uri>[];
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    });
    final model = await _open(cache, sent: sent);

    await Future.wait([model.loadMore(), model.loadMore()]);

    expect(sent, hasLength(1), reason: 'One page loads at a time');
    expect(cache.nextPagesStored, ['page2'], reason: 'The page is stored once');
  });

  test('F43 Should fill an empty list with a write told while its cache was read', () async {
    final cache = _Cache({})..readHeld = Completer();
    final opening = _open(cache);
    await Future<void>.delayed(Duration.zero);

    cache.storedEvents.add(_chunk.hash);
    final held = cache.readHeld!;
    cache.readHeld = null;
    cache.pages = {
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'next'),
      ],
    };
    held.complete();
    final model = await opening;
    await Future<void>.delayed(Duration.zero);

    expect(model.feed.shown.map((chain) => chain.id), [
      'a1',
    ], reason: 'The read missed the write, so the empty list reads the cache again');
  });

  test('Should keep the spinner at the bottom through a rebuild during a next page', () async {
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    })..nextPageHeld = Completer();
    final model = await _open(cache);

    final loading = model.loadMore();
    await Future<void>.delayed(Duration.zero);
    await model.rebuild();

    expect(model.state.loadingMore, isTrue, reason: 'A rebuild during a next page keeps the spinner');
    cache.nextPageHeld!.complete();
    await loading;
  });

  test('Should drop the error at the bottom of the old list at a rebuild', () async {
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    });
    final model = await _open(cache, status: 503);
    await model.loadMore();

    await model.rebuild();

    expect(model.state.bottomError, isNull, reason: 'The new list drops the error card of the old one');
  });

  test('F68 Should warn after a next page with posts of other accounts, until a rebuild', () async {
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'page2'),
      ],
    });
    final model = await _open(cache);
    expect(model.state.hasUnrelatedPosts, isFalse, reason: 'The cache holds only posts of the chunk');

    await model.loadMore();
    expect(model.state.hasUnrelatedPosts, isTrue, reason: 'X answered posts of accounts the chunk does not search');

    await model.rebuild();
    expect(model.state.hasUnrelatedPosts, isFalse, reason: 'The rebuild reads the warning from the cache again');
  });

  test('F43 Should fill an empty list with a chunk added that already holds posts', () async {
    final other = SharedSearchFeedChunk([account('b')], includeReplies: true, includeRetweets: true);
    final cache = _Cache({
      other.hash: [
        CachedPage([_post('b1', 1)], 'next'),
      ],
    });
    final model = await _open(cache);

    model.withChunks([other]);
    await Future<void>.delayed(Duration.zero);

    expect(model.feed.shown.map((chain) => chain.id), ['b1'],
        reason: 'A new chunk may already hold posts, shared with another feed');
  });

  test('F41 Should not rebuild a list with posts when its chunks change', () async {
    final other = SharedSearchFeedChunk([account('b')], includeReplies: true, includeRetweets: true);
    final cache = _Cache({
      _chunk.hash: [
        CachedPage([_post('a1', 1)], 'next'),
      ],
      other.hash: [
        CachedPage([_post('b1', 1)], 'next'),
      ],
    });
    final model = await _open(cache);

    model.withChunks([other]);
    await Future<void>.delayed(Duration.zero);

    expect(model.feed.shown.map((chain) => chain.id), ['a1'], reason: 'The list on screen stays until a rebuild');
  });
}
