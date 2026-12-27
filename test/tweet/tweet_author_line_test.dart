import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/ui/dates.dart';

import '../profile/pump_profile.dart';
import '../ui/pump_app.dart';
import 'pump_tweets.dart';

void main() {
  testWidgets('Should show the whole exact date of a post when it takes more than half of the line', (tester) async {
    tester.view
      ..physicalSize = const Size(600, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpInApp(
      tester,
      withAppModels(
        SingleChildScrollView(
          child: Column(
            children: [
              for (final chain in profileTimeline('UserOriginalsTimeline', quaxTestsId))
                TweetConversation(id: chain.id, username: null, isPinned: false, tweets: chain.tweets),
            ],
          ),
        ),
      ),
      settle: false,
      prefs: {optionUseAbsoluteTimestamp: true},
    );

    expect(tester.takeException(), isNull, reason: 'The name, handle and date should fit on the line');
    final dates = find.descendant(of: find.byType(Timestamp), matching: find.byType(RichText));
    expect(dates, findsWidgets, reason: 'The posts should show their date');
    for (final date in tester.renderObjectList<RenderParagraph>(dates)) {
      expect(date.didExceedMaxLines, isFalse, reason: 'The date should not be cut');
    }
  });

  testWidgets('Should keep the exact date on the line on a small screen with a large text', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final post = profileTimeline('UserOriginalsTimeline', quaxTestsId).first;

    await pumpInApp(
      tester,
      withAppModels(
        SingleChildScrollView(
          child: TweetConversation(id: post.id, username: null, isPinned: false, tweets: post.tweets),
        ),
      ),
      settle: false,
      prefs: {optionUseAbsoluteTimestamp: true},
    );

    final line = tester.getRect(find.ancestor(of: find.byType(Timestamp), matching: find.byType(Row)).first);
    expect(tester.getRect(find.byType(Timestamp).first).right, lessThanOrEqualTo(line.right),
        reason: 'The date should not run off its line');
  });
}
