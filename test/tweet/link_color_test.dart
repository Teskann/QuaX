import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/_expandable_tweet_text.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/ui/app_theme.dart';

import '../fixtures.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'pump_tweets.dart';

const _postWithEntities = '2095921351106146703';

Future<void> _pumpPost(WidgetTester tester, ThemeData theme) async {
  final chains = Twitter.parseTweetDetail(fixture('TweetDetail', _postWithEntities).body).chains;
  await pumpInApp(
      tester,
      withAppModels(Theme(
        data: theme,
        child: SingleChildScrollView(
          child: Column(
            children: chains
                .map((chain) => TweetConversation(id: chain.id, username: null, isPinned: false, tweets: chain.tweets))
                .toList(),
          ),
        ),
      )),
      settle: false);
}

/// The tappable parts of [span] with the color each is drawn in, the parents' color passing to their children.
Iterable<MapEntry<String, Color?>> _tappableColors(InlineSpan span, Color? inherited) {
  final color = span.style?.color ?? inherited;
  if (span is! TextSpan) return const [];
  return [
    if (span.recognizer is TapGestureRecognizer) MapEntry(span.text ?? '', color),
    ...?span.children?.expand((child) => _tappableColors(child, color)),
  ];
}

Map<String, Color?> _linkColors(WidgetTester tester) {
  final text = tester.widget<ExpandableTweetText>(
      find.descendant(of: tweetTile(_postWithEntities), matching: find.byType(ExpandableTweetText)).first);
  return Map.fromEntries(text.textSpans.expand((span) => _tappableColors(span, null)));
}

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  Future<void> expectLinks(WidgetTester tester, Brightness brightness, AccentColor accent, Color color, String reason) async {
    await _pumpPost(tester, appThemeOf(brightness: brightness, accent: shownAccent(accent, brightness)));

    expect(_linkColors(tester).keys, ['#QuaXRunes', '@jack', 'flutter.dev'],
        reason: 'The hashtag, the mention and the link of the post should be tappable');
    expect(_linkColors(tester).values, everyElement(color), reason: reason);
  }

  for (final brightness in Brightness.values) {
    testWidgets('Should draw the links in the accent color in the ${brightness.name} theme', (tester) async {
      await expectLinks(tester, brightness, AccentColor.green, AccentColor.green.color, 'Links should follow the accent picked');
    });

    testWidgets('Should keep the links blue with the white accent in the ${brightness.name} theme', (tester) async {
      await expectLinks(tester, brightness, AccentColor.white, twitterBlue, 'Links should stand out from the text around them');
    });
  }
}
