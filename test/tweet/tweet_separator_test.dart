import 'package:dart_twitter_api/twitter_api.dart' show User;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/tweet_card_style.dart';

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
  Brightness brightness = Brightness.dark,
  bool trueBlack = false,
  bool trueBlackCards = false,
  List<String> ids = const ['1'],
}) => pumpInApp(
  tester,
  Theme(
    data: ThemeData(brightness: brightness),
    child: withAppModels(
      SingleChildScrollView(
        child: TweetConversation(id: '1', username: null, isPinned: false, tweets: ids.map(_post).toList()),
      ),
    ),
  ),
  settle: false,
  prefs: {optionThemeTrueBlack: trueBlack, optionThemeTrueBlackTweetCards: trueBlackCards},
);

void main() {
  for (final ids in const [
    ['1'],
    ['1', '2'],
  ]) {
    testWidgets('Should draw one line, below the card, for ${ids.length} posts with true black cards', (tester) async {
      await _pumpPosts(tester, trueBlack: true, trueBlackCards: true, ids: ids);

      expect(_line, findsOneWidget, reason: 'Black cards on a black page have nothing else to tell them apart');
      expect(
        find.ancestor(of: _line, matching: find.byType(Card)),
        findsNothing,
        reason: 'The line separates two cards, so it should not be inside one',
      );
    });
  }

  testWidgets('Should draw the line as soon as true black cards are chosen', (tester) async {
    await _pumpPosts(tester, trueBlack: true);

    PrefService.of(
      tester.element(find.byType(TweetConversation)),
      listen: false,
    ).set(optionThemeTrueBlackTweetCards, true);
    await tester.pump();

    expect(_line, findsOneWidget, reason: 'The posts on the screen are now black');
  });

  testWidgets('Should draw no line in the dark theme', (tester) async {
    await _pumpPosts(tester);
    expect(_line, findsNothing, reason: 'The cards already stand out from the page');
  });

  testWidgets('Should draw no line when only the page is true black', (tester) async {
    await _pumpPosts(tester, trueBlack: true);
    expect(_line, findsNothing, reason: 'Grey cards already stand out from a black page');
  });

  testWidgets('Should draw no line in the light theme, even with true black cards chosen', (tester) async {
    await _pumpPosts(tester, brightness: Brightness.light, trueBlack: true, trueBlackCards: true);
    expect(_line, findsNothing, reason: 'True black only applies to the dark theme');
  });
}
