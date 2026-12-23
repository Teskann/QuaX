import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/search/search.dart';
import 'package:quax/user.dart';
import 'package:quax/ui/skeleton.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  final people = fixture('SearchTimeline', 'quax-605beb', unstable: true);

  Iterable<Map> searchesOf(List<Uri> uris) => uris
      .where((uri) => uri.pathSegments.last == 'SearchTimeline')
      .map((uri) => jsonDecode(uri.queryParameters['variables']!) as Map);

  List<String> productsOf(List<Uri> uris) => searchesOf(uris).map((search) => search['product'] as String).toList();

  List<String> peopleSearchedIn(List<Uri> uris) =>
      searchesOf(uris).where((search) => search['product'] == 'People').map((s) => s['rawQuery'] as String).toList();

  Future<void> type(WidgetTester tester, String words) async {
    await tester.enterText(find.byType(TextField), words);
    // The search waits for the typing to stop
    await tester.pump(const Duration(milliseconds: 800));
    await pumpUntilLoaded(tester);
  }

  group('F6: a search only loads the tab shown, as on X', () {
    testWidgets('Should send a single search when a search opens', (tester) async {
      final uris = <Uri>[];
      await pumpScreen(tester, const ResultsScreen(),
          arguments: SearchArguments(SearchTab.top, query: 'quax'),
          fixtures: {'SearchTimeline': people},
          requestedUris: uris);

      expect(productsOf(uris), ['Top'], reason: 'X loads only the tab shown, so People should wait for its opening');
    });

    testWidgets('Should load the People tab when it is opened', (tester) async {
      final uris = <Uri>[];
      await pumpScreen(tester, const ResultsScreen(),
          arguments: SearchArguments(SearchTab.top, query: 'quax'),
          fixtures: {'SearchTimeline': people},
          requestedUris: uris);
      await tester.tap(find.byIcon(Icons.person_search));
      await pumpUntilLoaded(tester);

      expect(productsOf(uris), ['Top', 'People'], reason: 'Opening People should search the people');
      expect(find.byType(UserTile), findsWidgets, reason: 'The people found should be listed');
    });

    testWidgets('Should load the People tab again with its Retry', (tester) async {
      final uris = <Uri>[];
      final fixtures = <String, Fixture>{};
      await pumpScreen(tester, const ResultsScreen(),
          arguments: SearchArguments(SearchTab.people, query: 'quax'), fixtures: fixtures, requestedUris: uris);
      expect(find.text('Retry'), findsOneWidget, reason: 'The first load fails, as no answer is recorded yet');

      fixtures['SearchTimeline'] = people;
      await tester.tap(find.text('Retry'));
      await pumpUntilLoaded(tester);

      expect(productsOf(uris), ['People', 'People'], reason: 'Retry should send the search of the people again');
      expect(find.byType(UserTile), findsWidgets, reason: 'The people found should be listed after the retry');
    });

    testWidgets('Should search the new words of the bar while People is shown', (tester) async {
      final uris = <Uri>[];
      await pumpScreen(tester, const ResultsScreen(),
          arguments: SearchArguments(SearchTab.people, query: 'quax'),
          fixtures: {'SearchTimeline': people},
          requestedUris: uris);
      await type(tester, 'flutter');

      expect(peopleSearchedIn(uris), ['quax', 'flutter'], reason: 'People shown should follow the words of the bar');
    });

    testWidgets('Should search the new words once when People is opened after a new search', (tester) async {
      final uris = <Uri>[];
      await pumpScreen(tester, const ResultsScreen(),
          arguments: SearchArguments(SearchTab.top, query: 'quax'),
          fixtures: {'SearchTimeline': people},
          requestedUris: uris);
      await type(tester, 'flutter');

      expect(peopleSearchedIn(uris), isEmpty, reason: 'People is not shown, so a new search should not load it');

      for (final icon in [Icons.person_search, Icons.trending_up, Icons.person_search]) {
        await tester.tap(find.byIcon(icon));
        await pumpUntilLoaded(tester);
      }

      expect(peopleSearchedIn(uris), ['flutter'], reason: 'The people of a search should be asked for once');
    });

    testWidgets('Should hide the people of the last words while the new ones load', (tester) async {
      await pumpScreen(tester, const ResultsScreen(),
          arguments: SearchArguments(SearchTab.people, query: 'quax'), fixtures: {'SearchTimeline': people});
      await tester.enterText(find.byType(TextField), 'flutter');
      // Past the wait for the typing to stop, before the answer of X
      await tester.pump(const Duration(milliseconds: 760));

      expect(find.byType(SkeletonPage), findsOneWidget, reason: 'The people found for quax do not match flutter, so the new ones show as loading');
      await pumpUntilLoaded(tester);
    });

    testWidgets('Should load People again when it is opened after an error', (tester) async {
      final fixtures = <String, Fixture>{};
      await pumpScreen(tester, const ResultsScreen(),
          arguments: SearchArguments(SearchTab.people, query: 'quax'), fixtures: fixtures);

      expect(find.text('Retry'), findsOneWidget, reason: 'The first load fails, as no answer is recorded yet');

      fixtures['SearchTimeline'] = people;
      for (final icon in [Icons.trending_up, Icons.person_search]) {
        await tester.tap(find.byIcon(icon));
        await pumpUntilLoaded(tester);
      }

      expect(find.byType(UserTile), findsWidgets, reason: 'Coming back to People after an error should try again');
    });

    testWidgets('Should show no people without a request when the bar is empty', (tester) async {
      final uris = <Uri>[];
      await pumpScreen(tester, const ResultsScreen(),
          arguments: SearchArguments(SearchTab.people), fixtures: {'SearchTimeline': people}, requestedUris: uris);

      expect(peopleSearchedIn(uris), isEmpty, reason: 'There are no words to search');
      expect(find.text('No results'), findsOneWidget, reason: 'An empty bar finds nobody');
    });
  });
}
