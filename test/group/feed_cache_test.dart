import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_cache.dart';

import '../fixtures.dart';

List<TweetChain> _chains() =>
    Twitter.parseSearchTimeline(fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true).body).chains;

void main() {
  group('unseenChains()', () {
    test('Should list once a tweet sent by two chunks', () {
      final chains = _chains();

      final unseen = unseenChains([...chains, ...chains]);

      expect(unseen.map((e) => e.id), chains.map((e) => e.id), reason: 'Each tweet should be listed once');
    });

    test('Should list the new reply of a conversation, and its other posts where they were', () {
      TweetChain conversation(List<String> posts) =>
          TweetChain(id: '1', tweets: [for (final post in posts) TweetWithCard()..idStr = post], isPinned: false);

      final unseen = unseenChains([conversation(['3']), conversation(['1', '2']), conversation(['2', '3'])]);

      expect(unseen.map((chain) => chain.tweets.map((post) => post.idStr)), [['3'], ['1', '2']],
          reason: 'Every post of the conversation shows, once');
    });

    test('Should leave out the tweets already shown', () {
      final chains = _chains();

      final unseen = unseenChains(chains, chains.take(1));

      expect(unseen.map((e) => e.id), chains.skip(1).map((e) => e.id),
          reason: 'A tweet a previous page already listed should not come again at the bottom of the feed');
    });
  });
}
