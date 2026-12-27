import 'dart:io';

import 'package:dart_twitter_api/twitter_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/conversation.dart';

import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'pump_tweets.dart';

final _longText = [for (var line = 1; line <= 20; line++) 'Line $line'].join('\n');

TweetWithCard _longPost() => TweetWithCard()
  ..idStr = '1'
  ..fullText = _longText
  ..displayTextRange = [0, _longText.length]
  ..isQuoteStatus = false
  ..createdAt = DateTime.utc(2026)
  ..user = (User()
    ..name = 'Test'
    ..screenName = 'quax_tests');

Future<void> _pumpPost(WidgetTester tester, {String? openedId}) => pumpInApp(
  tester,
  withAppModels(
    SingleChildScrollView(
      child: TweetConversation(id: '1', username: null, isPinned: false, tweets: [_longPost()], openedId: openedId),
    ),
  ),
  settle: false,
);

double? _fontSizeOf(WidgetTester tester, Finder text) =>
    tester.widget<RichText>(find.descendant(of: text, matching: find.byType(RichText))).text.style?.fontSize;

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('Should fold a long post behind Show more, as large as its text', (tester) async {
    await _pumpPost(tester);
    final showMore = find.text('Show more');

    expect(showMore, findsOneWidget, reason: 'A long post should not fill the feed');
    final text = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(_fontSizeOf(tester, showMore), text.style.fontSize, reason: 'The link should look like a part of the post');
  });

  testWidgets('Should show the whole text of the opened post', (tester) async {
    await _pumpPost(tester, openedId: '1');

    expect(find.text('Show more'), findsNothing, reason: 'Who opens a post wants to read it');
  });
}
