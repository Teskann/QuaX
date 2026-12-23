import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/_feed.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/shown_feed_model.dart';
import 'package:quax/tweet/conversation.dart';

import '../fixture_client.dart';
import '../fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'open_feed.dart';

Future<void> _storePage(WidgetTester tester, String cursor) => tester.runAsync(() async {
      final page = Twitter.parseSearchTimeline(
          fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true).body);
      await FeedCache(Repository.writable).storeFirstPage(
          flutterDevChunk.hash, TweetStatus(chains: page.chains, cursorBottom: cursor, cursorTop: null));
    });

String? _sentCursor(Uri uri) => jsonDecode(uri.queryParameters['variables']!)['cursor'] as String?;

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());
  useFreshDatabase();

  testWidgets('F36 Should show the stored tweets when the feed opens, without asking X', (tester) async {
    await _storePage(tester, 'stored');
    final sent = <Uri>[];

    await openFeed(tester, FixtureTwitterClient({}, requestedUris: sent));

    expect(find.byType(TweetConversation), findsWidgets, reason: 'The stored tweets show at once');
    expect(sent, isEmpty, reason: 'The background refresh loads the new tweets, not the screen');
  });

  testWidgets('Should load the page after the stored ones at the bottom of the feed', (tester) async {
    await _storePage(tester, 'stored');
    final sent = <Uri>[];
    await openFeed(tester, FixtureTwitterClient({}, requestedUris: sent));

    await tester.fling(find.byType(TweetConversation).first, const Offset(0, -20000), 5000);
    await settleFeed(tester);

    expect(sent.map(_sentCursor), contains('stored'),
        reason: 'The stored tweets are in the list that loads the next pages, from where they end');
  });

  Widget feedOf(ShownFeedHolder holder, List<FeedChunk> chunks) => withAppModels(
    Provider.value(
      value: holder,
      child: SubscriptionGroupFeed(
        group: SubscriptionGroupGet(
          id: '-1',
          name: 'Group',
          icon: '',
          subscriptions: [flutterDev],
          includeReplies: true,
          includeRetweets: true,
        ),
        chunks: chunks,
      ),
    ),
  );

  final otherChunk = SharedSearchFeedChunk([flutterDev], includeReplies: false, includeRetweets: true);

  testWidgets('F41 Should keep the list on screen when the chunks of the feed change', (tester) async {
    await _storePage(tester, 'stored');
    final sent = <Uri>[];
    Twitter.client = FixtureTwitterClient({}, requestedUris: sent);
    final holder = ShownFeedHolder();
    await pumpInApp(tester, feedOf(holder, [flutterDevChunk]), settle: false, prefs: {optionMediaDisableAutoload: true});
    await settleFeed(tester);
    final shown = tester.widgetList<TweetConversation>(find.byType(TweetConversation)).map((w) => w.id).toList();

    await pumpInApp(tester, feedOf(holder, [otherChunk]), settle: false, prefs: {optionMediaDisableAutoload: true});
    await settleFeed(tester);

    expect(tester.widgetList<TweetConversation>(find.byType(TweetConversation)).map((w) => w.id), shown,
        reason: 'The posts on screen stay until the next rebuild');
    expect(sent, isEmpty, reason: 'Changing a group asks X nothing');
  });

  testWidgets('F41 Should follow the chunks of a feed reopened after they changed', (tester) async {
    final holder = ShownFeedHolder();
    Twitter.client = FixtureTwitterClient({});
    await pumpInApp(tester, feedOf(holder, [flutterDevChunk]), settle: false, prefs: {optionMediaDisableAutoload: true});
    await settleFeed(tester);
    await pumpInApp(tester, const SizedBox(), settle: false);

    await pumpInApp(tester, feedOf(holder, [otherChunk]), settle: false, prefs: {optionMediaDisableAutoload: true});
    await settleFeed(tester);

    final model = holder.open(() => throw StateError('already made'));
    expect(model.feed.hashes, {otherChunk.hash}, reason: 'The list kept by the page follows the new chunks');
  });
}
