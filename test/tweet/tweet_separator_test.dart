import 'package:dart_twitter_api/twitter_api.dart' show User;
import 'package:flutter_test/flutter_test.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/ui/paged_results.dart';

import '../ui/pump_app.dart';
import 'pump_tweets.dart';

TweetWithCard _post(String id) => TweetWithCard()
  ..idStr = id
  ..fullText = 'Post $id'
  ..displayTextRange = [0, 6]
  ..replyCount = 0
  ..retweetCount = 0
  ..quoteCount = 0
  ..favoriteCount = 0
  ..user = (User()
    ..name = 'QuaX'
    ..screenName = 'quax');

final _line = find.descendant(of: find.byType(TweetSeparator), matching: find.byType(Divider));

Future<void> _pumpPosts(
  WidgetTester tester, {
  List<String> ids = const ['1'],
}) => pumpInApp(
  tester,
  withAppModels(
    SingleChildScrollView(
      child: TweetConversation(id: '1', username: null, isPinned: false, tweets: ids.map(_post).toList()),
    ),
  ),
  settle: false,
);

void main() {
  testWidgets('Should draw no line in a post, nor in a thread', (tester) async {
    await _pumpPosts(tester, ids: ['1', '2']);

    expect(_line, findsNothing, reason: 'The lines are between the posts, which a thread keeps together');
  });

  testWidgets('Should draw a line between two posts only', (tester) async {
    final controller = PagingController<int, String>(getNextPageKey: (_) => null, fetchPage: (_) => []);
    addTearDown(controller.dispose);
    controller.value = PagingState(pages: const [['1', '2']], keys: const [0], hasNextPage: false);
    await pumpInApp(
      tester,
      PagedResults<String>(
        controller: controller,
        itemBuilder: (_, id) => SizedBox(height: 50, child: Text(id)),
        separator: const TweetSeparator(),
        skeleton: const SizedBox(),
        errorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
      ),
    );

    expect(_line, findsOneWidget, reason: 'The last post has nothing to be told apart from');
    final line = tester.getTopLeft(_line).dy;
    expect(line, greaterThan(tester.getTopLeft(find.text('1')).dy), reason: 'The line should follow the first post');
    expect(line, lessThan(tester.getTopLeft(find.text('2')).dy), reason: 'The line should come before the second post');
  });
}
