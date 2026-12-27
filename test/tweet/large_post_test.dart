import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/status.dart';
import 'package:quax/tweet/tweet.dart';

import '../fixtures.dart';
import 'pump_tweets.dart';

void main() {
  testWidgets('Should draw the main post large and the opened reply like the others', (tester) async {
    const reply = '2095915988608823380';
    final recorded = fixture('TweetDetail', reply);
    final posts = Twitter.parseTweetDetail(recorded.body).chains.expand((chain) => chain.tweets);
    final main = posts.firstWhere((post) => post.inReplyToStatusIdStr == null).idStr!;

    await ignoringOverflow(
      () => pumpScreen(
        tester,
        const StatusScreen(),
        arguments: StatusScreenArguments(id: reply, username: 'quax_tests'),
        fixtures: {'TweetDetail': recorded},
      ),
    );
    TweetTile tile(String id) => tester.widget(tweetTile(id));

    expect(tile(main).large, isTrue, reason: 'The post everyone answers should stand out');
    expect(tile(reply).large, isFalse, reason: 'A reply should not change size once opened');
    expect(tile(reply).tweetOpened, isTrue, reason: 'The opened reply should still show its whole text');

    final highlights = tester
        .widgetList<DecoratedBoxTransition>(
          find.ancestor(of: tweetTile(reply), matching: find.byType(DecoratedBoxTransition)),
        )
        .where((box) => box.position == DecorationPosition.foreground)
        .map((box) => (box.decoration.value as BoxDecoration).color?.a ?? 0);
    expect(highlights, contains(greaterThan(0)), reason: 'The highlight shows which reply was opened, above its background');

    // Until the highlight ends
    await tester.pump(const Duration(seconds: 5));
  });
}
