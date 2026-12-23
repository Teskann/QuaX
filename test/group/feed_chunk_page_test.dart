import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunk_page.dart';

import '../fixture_client.dart';
import '../fixtures.dart';
import '../lists/pump_list.dart';
import '../subscriptions/fixtures.dart';

void main() {
  /// Asks a page of [chunk] after [cursor], answered with the recorded [page] of [operation]. Gives the requests
  /// sent and the page.
  Future<(List<Uri>, TweetStatus)> loadTimeline(FeedChunk chunk, String operation, String page, {String? cursor}) async {
    final sent = <Uri>[];
    Twitter.client = FixtureTwitterClient({operation: fixture(operation, page, unstable: true)}, requestedUris: sent);
    final answer = await fetchChunkPage(chunk, cursor);
    return (sent, answer);
  }

  Map<String, dynamic> variablesOf(Uri uri) => jsonDecode(uri.queryParameters['variables']!);

  group('A community', () {
    final communityChunk = CommunityFeedChunk(followedCommunity('Flutter'));

    Future<(List<Uri>, TweetStatus)> load({String? cursor}) =>
        loadTimeline(communityChunk, 'CommunityTweetsTimeline', 'vars-a65415', cursor: cursor);

    test('Should load the latest posts of a community rather than search it', () async {
      final (sent, page) = await load();

      expect(
        sent.single.path,
        endsWith('/CommunityTweetsTimeline'),
        reason: 'X cannot search the posts of a community',
      );
      expect(
        variablesOf(sent.single)['communityId'],
        communityChunk.community.id,
        reason: 'The timeline should be the one of the community followed',
      );
      expect(
        variablesOf(sent.single)['rankingMode'],
        'Recency',
        reason: 'A feed shows the latest posts, not the top ones',
      );
      expect(page.chains, isNotEmpty, reason: 'The posts of the community should fill the chunk');
    });

    test('Should end at a page that leads to itself', () async {
      final (_, first) = await load();

      final (_, again) = await load(cursor: first.cursorBottom);

      expect(first.cursorBottom, isNotNull, reason: 'The first page has a next one');
      expect(again.cursorBottom, isNull, reason: 'The feed would ask X the same page without end');
    });

    test('Should go on with the next posts of the community', () async {
      final (_, first) = await load();

      final (sent, _) = await load(cursor: first.cursorBottom);

      expect(
        sent.single.path,
        endsWith('/CommunityTweetsTimeline'),
        reason: 'The next page comes from the community too',
      );
      expect(variablesOf(sent.single)['cursor'], first.cursorBottom,
          reason: 'The next page starts where the first one ended');
    });
  });

  group('A list', () {
    final listChunk = ListFeedChunk(
      ListSubscription.fromList(recordedList),
      includeReplies: false,
      includeRetweets: false,
    );

    test('Should give the posts X finds for a list', () async {
      final (sent, page) = await loadTimeline(
        listChunk,
        'SearchTimeline',
        'list-$recordedListId-filter-replies-filter-retweets',
      );

      expect(
        variablesOf(sent.single)['rawQuery'],
        listChunk.query,
        reason: 'The chunk should search the list with the filters of the group',
      );
      expect(page.chains, isNotEmpty, reason: 'The posts of the list should fill the chunk');
    });
  });
}
