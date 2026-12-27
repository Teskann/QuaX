import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/search/search.dart';
import 'package:quax/tweet/conversation.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';

Future<List<Uri>> _openTop(WidgetTester tester) async {
  final uris = <Uri>[];
  await pumpScreen(
    tester,
    const ResultsScreen(),
    arguments: SearchArguments(SearchTab.top, query: 'dart'),
    fixtures: {'SearchTimeline': fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true)},
    requestedUris: uris,
  );
  return uris;
}

Future<void> _show(WidgetTester tester, String tab) async {
  await tester.tap(find.text(tab));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await pumpUntilLoaded(tester);
}

double _firstPostTop(WidgetTester tester) => tester.getTopLeft(find.byType(TweetConversation).first).dy;

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('Should keep the posts of a tab built while another one is shown', (tester) async {
    await _openTop(tester);
    final post = tester.element(find.byType(TweetConversation).first);

    await _show(tester, 'Latest');

    expect(post.mounted, isTrue, reason: 'Building the posts again at each swipe makes it lag');
  });

  testWidgets('Should scroll each tab on its own', (tester) async {
    await _openTop(tester);
    await _show(tester, 'Latest');
    final top = _firstPostTop(tester);

    await tester.drag(find.byType(TabBarView), const Offset(0, -300));
    await tester.pump(const Duration(seconds: 1));
    expect(_firstPostTop(tester), lessThan(top), reason: 'The tab shown should scroll');
    await _show(tester, 'Top');

    expect(_firstPostTop(tester), top, reason: 'The tab that was hidden should not have scrolled');
  });

  testWidgets('Should send a new search for the tab shown only', (tester) async {
    final uris = await _openTop(tester);
    await _show(tester, 'Latest');
    uris.clear();

    await tester.enterText(find.byType(SearchBar), 'flutter');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    await pumpUntilLoaded(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(uris.map((uri) => (jsonDecode(uri.queryParameters['variables']!) as Map)['product']), [
      'Latest',
    ], reason: 'The hidden tabs should not use up the rate limit');
  });
}
