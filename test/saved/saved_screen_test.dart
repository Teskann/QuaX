import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/home/_saved.dart';
import 'package:quax/saved/saved_tab_order.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/tweet/tweet_skeleton.dart';
import 'package:quax/ui/back_interceptors.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/filters_button.dart';
import 'package:quax/ui/filters_page.dart';
import 'package:quax/ui/search_field.dart';

import '../fixtures.dart';
import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart' show pumpUntil, pumpUntilFound, pumpUntilGone, useTallScreen;
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'saved_posts.dart';

Finder get _selectedTab => find.byWidgetPredicate((widget) => widget is ChoiceChip && widget.selected);

String? _openTab(WidgetTester tester) => (tester.widget<ChoiceChip>(_selectedTab).label as Text).data;

List<String> _shownPosts(WidgetTester tester) =>
    tester.widgetList<SavedTweetTile>(find.byType(SavedTweetTile)).map((tile) => tile.id).toList();

/// Opens the page on the [saved] posts, the last one saved last.
Future<void> _openWithPosts(WidgetTester tester, List<String> saved, {Map<String, dynamic> prefs = const {}}) async {
  useTallScreen(tester);
  await tester.runAsync(() => saveRecordedPosts(saved));
  await _openSavedScreen(tester, prefs: {optionMediaDisableAutoload: true, ...prefs});
  await pumpUntilFound(tester, find.byType(SavedTweetTile));
}

Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Search your saved posts'));
  await tester.pump();
}

Future<void> _search(WidgetTester tester, String query) async {
  await _openSearch(tester);
  await tester.enterText(find.byType(SearchField), query);
  await tester.pump();
}

Finder get _filterChoices => find.byWidgetPredicate((widget) => widget is FilterChoices);

/// Picks [choices] in the filters page, then asks for the results.
Future<void> _filter(WidgetTester tester, List<String> choices) async {
  await tester.tap(find.byType(FiltersButton));
  await _pumpTransition(tester);
  for (final choice in choices) {
    await tester.tap(find.descendant(of: _filterChoices, matching: find.text(choice)));
    await tester.pump();
  }
  await tester.tap(find.text('Show results'));
  await _pumpTransition(tester);
}

Future<void> _closeChip(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.widgetWithText(InputChip, label), matching: find.byIcon(Icons.clear)));
  await tester.pump();
}

/// Images never finish loading in tests, so the page cannot settle.
Future<void> _pumpTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

class _FailingOnceFolders extends SavedTweetFolderModel {
  bool _failed = false;

  @override
  Future<void> listFolders() {
    if (_failed) return super.listFolders();
    _failed = true;
    return execute(() async => throw Exception('The database is locked'));
  }
}

Future<void> _pumpSavedScreen(WidgetTester tester, SavedTweetFolderModel folders,
        {Map<String, dynamic> prefs = const {}}) =>
    pumpInApp(
      tester,
      BackInterceptorsScope(
        onBackNotUsed: (_) {},
        child: withAppModels(SavedScreen(scrollController: ScrollController())),
      ),
      settle: false,
      prefs: prefs,
      aboveApp: (app) => MultiProvider(
        providers: [
          Provider<SavedTweetFolderModel>.value(value: folders),
          Provider(create: (_) => BackInterceptors()..shownPage = savedPageId),
        ],
        child: app,
      ),
    );

Future<SavedTweetFolderModel> _openSavedScreen(WidgetTester tester, {Map<String, dynamic> prefs = const {}}) async {
  final folders = SavedTweetFolderModel();
  await _pumpSavedScreen(tester, folders, prefs: prefs);
  await pumpUntilFound(tester, _selectedTab);
  return folders;
}

void main() {
  useFreshDatabase();
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  setUp(() async {
    final database = await Repository.writable();
    for (final (position, name) in ['Cats', 'Dogs'].indexed) {
      await database.insert(tableSavedTweetFolder, {
        'id': name.toLowerCase(),
        'name': name,
        'position': position,
        'created_at': DateTime(2026).toIso8601String(),
      });
    }
  });

  final dogsFirst = {
    optionSavedTabOrder: jsonEncode(['dogs', savedTabAll, 'cats']),
  };

  testWidgets('Should open on "All" when the tabs were never reordered', (tester) async {
    await _openSavedScreen(tester);

    expect(_openTab(tester), 'All', reason: '"All" is the first tab by default');
  });

  /// Saves a post by id, each in its folders.
  Future<void> savePosts(WidgetTester tester, Map<String, List<String>> folderIdsByPost) => tester.runAsync(() async {
        final post =
            Twitter.parseTweetDetail(fixture('TweetDetail', '2095921351106146703').body).chains.first.tweets.first;
        final database = await Repository.writable();
        for (final MapEntry(key: id, value: folderIds) in folderIdsByPost.entries) {
          await database.insert(tableSavedTweet, {'id': id, 'content': jsonEncode(post.toJson())});
          for (final folderId in folderIds) {
            await database.insert(tableSavedTweetFolderMember, {'folder_id': folderId, 'tweet_id': id});
          }
        }
      });

  testWidgets('Should show a post in each of its folders, and not in "Unfiled"', (tester) async {
    await savePosts(tester, {'of both': ['cats', 'dogs']});
    await _openSavedScreen(tester);
    await pumpUntilFound(tester, find.byType(SavedTweetTile));

    for (final (tab, posts) in [('Cats', ['of both']), ('Dogs', ['of both']), ('Unfiled', <String>[])]) {
      await tester.tap(find.widgetWithText(ChoiceChip, tab));
      await tester.pump();
      expect(_shownPosts(tester), posts, reason: 'The tab "$tab" should follow the folders of the post');
    }
  });

  testWidgets('Should show a post in "Unfiled" while its folder is not restored', (tester) async {
    await savePosts(tester, {'restored alone': ['restored later']});
    await _openSavedScreen(tester);
    await pumpUntilFound(tester, find.byType(SavedTweetTile));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Unfiled'));
    await tester.pump();

    expect(_shownPosts(tester), ['restored alone'], reason: 'The post would otherwise show in no tab but "All"');
  });

  testWidgets('Should open on the folder the user put first', (tester) async {
    await savePosts(tester, {'of dogs': ['dogs'], 'unfiled': []});

    await _openSavedScreen(tester, prefs: dogsFirst);
    await pumpUntilFound(tester, find.byType(SavedTweetTile));

    expect(_openTab(tester), 'Dogs', reason: 'The first tab of Manage folders is the one to open on');
    expect(_shownPosts(tester), ['of dogs'],
        reason: 'The posts shown should be those of the folder');
  });

  testWidgets('Should open on the first tab shown when "All" is hidden', (tester) async {
    await _openSavedScreen(tester, prefs: {optionSavedShowAllTab: false});

    expect(_openTab(tester), 'Cats', reason: 'A hidden tab cannot be the one to open on');
  });

  testWidgets('Should show the error when the posts fail to load before the folders', (tester) async {
    await tester.runAsync(() async => (await Repository.writable()).execute('DROP TABLE $tableSavedTweet'));

    await _openSavedScreen(tester);
    await pumpUntilGone(tester, find.byType(TweetsSkeletonPage));

    expect(find.byType(FullPageErrorWidget), findsOneWidget,
        reason: 'An empty page would let the user believe their saved posts are lost');
  });

  testWidgets('Should show the error when the folders fail to load, and the tabs after a retry', (tester) async {
    final folders = _FailingOnceFolders();
    await _pumpSavedScreen(tester, folders, prefs: dogsFirst);
    await pumpUntilFound(tester, find.byType(FullPageErrorWidget));

    expect(find.byType(ChoiceChip), findsNothing, reason: 'Without the folders, the tab to open on is unknown');

    tester.widget<FullPageErrorWidget>(find.byType(FullPageErrorWidget)).onRetry!();
    await pumpUntilFound(tester, _selectedTab);
    expect(_openTab(tester), 'Dogs', reason: 'The retry should load the folders and open on the first tab');
  });

  testWidgets('Should go back to the first tab when the folder on screen is deleted', (tester) async {
    final folders = await _openSavedScreen(tester, prefs: dogsFirst);

    await tester.tap(find.text('Cats'));
    await tester.pump();
    expect(_openTab(tester), 'Cats', reason: 'A tap on a tab should open it');

    await tester.runAsync(() => folders.deleteFolder('cats'));
    await pumpUntilGone(tester, find.text('Cats'));
    expect(_openTab(tester), 'Dogs', reason: 'Without the folder it was on, the page should show its first tab');
  });

  testWidgets('Should hide the search bar and its filters until the search is opened', (tester) async {
    await _openWithPosts(tester, [photoPost]);
    expect(find.byType(SearchField), findsNothing, reason: 'The page should open on its title');
    expect(find.byType(FiltersButton), findsNothing, reason: 'The filters belong to the search');

    await _openSearch(tester);
    expect(find.byType(SearchField), findsOneWidget, reason: 'The search button should open the search bar');
    expect(find.byType(FiltersButton), findsOneWidget, reason: 'The bar should hold the filters button');
  });

  testWidgets('Should show only the posts matching the search, then all of them once it is closed', (tester) async {
    await _openWithPosts(tester, [photoPost, gifPost]);

    await _search(tester, 'gif');
    expect(_shownPosts(tester), [gifPost], reason: 'Only the post with the word should show');

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(_shownPosts(tester), [gifPost, photoPost], reason: 'Closing the search should bring every post back');
    expect(find.byType(SearchField), findsNothing, reason: 'The arrow should close the search bar');
  });

  testWidgets('Should filter by media on top of the search', (tester) async {
    await _openWithPosts(tester, [photoPost, gifPost, photosAndVideosPost]);

    await _search(tester, 'photo');
    await _filter(tester, ['GIFs']);
    expect(_shownPosts(tester), isEmpty, reason: 'No post has both the word and a GIF');
    expect(find.text('No results'), findsOneWidget, reason: 'The page should not claim that nothing was saved');

    await _filter(tester, ['Images']);
    expect(_shownPosts(tester), [photoPost], reason: 'Only the post with the word and an image should show');
  });

  testWidgets('Should show the media filter as a chip that removes it', (tester) async {
    await _openWithPosts(tester, [photoPost, gifPost]);
    await _openSearch(tester);
    await _filter(tester, ['GIFs']);
    expect(_shownPosts(tester), [gifPost], reason: 'Only the GIF should show');

    await _closeChip(tester, 'GIFs');
    expect(_shownPosts(tester), [gifPost, photoPost], reason: 'Without the filter, every post should show');
    expect(find.byType(InputChip), findsNothing, reason: 'The chip should go with its filter');
  });

  testWidgets('Should combine the filters, and remove only the one of the chip closed', (tester) async {
    final article = savedArticle().id;
    await tester.runAsync(saveArticle);
    await _openWithPosts(tester, [photoPost, gifPost]);
    expect(_shownPosts(tester), [gifPost, photoPost, article], reason: 'Without a filter, every post should show');

    await _openSearch(tester);
    await _filter(tester, ['Exclude']);
    expect(_shownPosts(tester), [gifPost, photoPost], reason: 'The article should be hidden');
    await _filter(tester, ['GIFs']);
    expect(_shownPosts(tester), [gifPost], reason: 'Both filters should apply');

    await _closeChip(tester, 'GIFs');
    expect(_shownPosts(tester), [gifPost, photoPost], reason: 'The articles should still be hidden');
    await _closeChip(tester, 'Without articles');
    expect(_shownPosts(tester), [gifPost, photoPost, article], reason: 'No filter should be left');
  });

  testWidgets('Should drop the filters once the search is closed', (tester) async {
    await _openWithPosts(tester, [photoPost, gifPost]);
    await _openSearch(tester);
    await _filter(tester, ['GIFs']);

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(_shownPosts(tester), [gifPost, photoPost], reason: 'A filter with no button left would hide posts');
  });

  testWidgets('Should reset the filters and the order with "Clear all"', (tester) async {
    await _openWithPosts(tester, [photosAndVideosPost, gifPost, photoPost], prefs: {optionSavedOrder: 'posted.oldest_first'});
    await _openSearch(tester);
    await _filter(tester, ['GIFs']);

    await tester.tap(find.byType(FiltersButton));
    await _pumpTransition(tester);
    await tester.tap(find.text('Clear all'));
    await tester.pump();
    await tester.tap(find.text('Show results'));
    await _pumpTransition(tester);
    expect(_shownPosts(tester), [photoPost, gifPost, photosAndVideosPost],
        reason: 'Every post should show, the last saved first');
  });

  testWidgets('Should change nothing when the filters page is closed with its cross', (tester) async {
    await _openWithPosts(tester, [photoPost, gifPost]);
    await _openSearch(tester);

    await tester.tap(find.byType(FiltersButton));
    await _pumpTransition(tester);
    for (final choice in ['GIFs', 'Oldest first']) {
      await tester.tap(find.text(choice));
      await tester.pump();
    }
    await tester.tap(find.bySemanticsLabel('Close'));
    await _pumpTransition(tester);
    expect(_shownPosts(tester), [gifPost, photoPost], reason: 'Only "Show results" should apply the choices');
  });

  testWidgets('Should close the keyboard once the results are touched', (tester) async {
    await _openWithPosts(tester, [photoPost]);
    await _openSearch(tester);

    final gesture = await tester.startGesture(tester.getCenter(find.byType(SavedTweetTile)));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse, reason: 'It would come back after the post is opened and closed');
    await gesture.cancel();
  });

  testWidgets('Should bring back the search bar and the tabs swiped away from an empty result', (tester) async {
    await _openWithPosts(tester, [photoPost]);
    await _search(tester, 'nothing like this');

    for (final (by, found) in [(-200.0, findsNothing), (200.0, findsOneWidget)]) {
      await tester.dragFrom(const Offset(400, 500), Offset(0, by));
      await _pumpTransition(tester);
      for (final finder in [find.byType(SearchField), find.text('Cats')]) {
        expect(finder.hitTestable(), found, reason: 'The header should follow the finger both ways');
      }
    }
  });

  testWidgets('Should keep the keyboard closed on the results after the filters', (tester) async {
    await _openWithPosts(tester, [photoPost, gifPost]);
    await _openSearch(tester);
    expect(tester.testTextInput.isVisible, isTrue, reason: 'The search should open ready to type');

    await _filter(tester, ['GIFs']);
    expect(tester.testTextInput.isVisible, isFalse, reason: 'The keyboard would cover the results');
  });

  testWidgets('Should search the folder on screen only', (tester) async {
    await tester.runAsync(() => saveRecordedPosts([gifPost], folder: 'cats'));
    await _openWithPosts(tester, [photoPost]);

    await _search(tester, 'quax_tests');
    expect(_shownPosts(tester), unorderedEquals([gifPost, photoPost]), reason: '"All" should search every post');

    await tester.tap(find.text('Cats'));
    await tester.pump();
    expect(_shownPosts(tester), [gifPost], reason: 'The search should now apply to the folder');
  });

  testWidgets('Should search the liked posts too', (tester) async {
    await tester.runAsync(() async {
      await likePost(gifPost);
      await likePost(linkPost);
    });
    await _openWithPosts(tester, [photoPost]);

    await tester.tap(find.text('Likes'));
    await pumpUntilFound(tester, find.byType(SavedTweetTile));
    await _search(tester, 'gif');
    expect(_shownPosts(tester), [gifPost], reason: 'Only the liked post with the word should show');
  });

  testWidgets('Should close the search with the back button', (tester) async {
    await _openWithPosts(tester, [photoPost]);
    await _search(tester, 'nothing like this');

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(SearchField), findsNothing, reason: 'Back should close the search before the app');
    expect(_shownPosts(tester), [photoPost], reason: 'The posts should be back');
  });

  testWidgets('Should sort by the date posted once it is picked', (tester) async {
    // From the newest to the oldest
    const byDatePosted = [photosAndVideosPost, photoPost, gifPost];
    await _openWithPosts(tester, [photosAndVideosPost, gifPost, photoPost]);
    expect(_shownPosts(tester), [photoPost, gifPost, photosAndVideosPost], reason: 'The last saved comes first');

    await _openSearch(tester);
    await _filter(tester, ['Date posted']);
    expect(_shownPosts(tester), byDatePosted, reason: 'The newest post should come first');

    await _filter(tester, ['Oldest first']);
    expect(_shownPosts(tester), byDatePosted.reversed, reason: 'The oldest post should now come first');
  });

  testWidgets('Should open with the sort picked before', (tester) async {
    await _openWithPosts(tester, [photosAndVideosPost, gifPost, photoPost], prefs: {optionSavedOrder: 'posted.oldest_first'});

    expect(_shownPosts(tester), [gifPost, photoPost, photosAndVideosPost],
        reason: 'The sort and its direction should be remembered');
  });

  group('With enough posts to scroll', () {
    const statusBarHeight = 40.0;
    const middleOfPosts = Offset(400, 300);
    final visibleTitle = find.text('Saved').hitTestable();
    final visibleTabs = find.byType(ChoiceChip).hitTestable();

    Future<void> openSavedScreenWithManyPosts(WidgetTester tester) async {
      tester.view.padding = FakeViewPadding(top: statusBarHeight * tester.view.devicePixelRatio);
      addTearDown(tester.view.reset);
      await savePosts(tester, {for (var i = 0; i < 12; i++) 'post $i': [], 'of dogs': ['dogs']});
      await _openSavedScreen(tester);
      await pumpUntilFound(tester, find.byType(SavedTweetTile));
    }

    // The images never finish loading, so the page never settles
    Future<void> pumpSnap(WidgetTester tester) async {
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> dragVertically(WidgetTester tester, {required Offset from, required double by}) async {
      await tester.dragFrom(from, Offset(0, by));
      await pumpSnap(tester);
    }

    void expectTitleAndTabs(WidgetTester tester, {required bool shown, required String reason}) {
      expect(visibleTitle, shown ? findsOneWidget : findsNothing, reason: 'Title: $reason');
      expect(visibleTabs, shown ? findsWidgets : findsNothing, reason: 'Tabs: $reason');
      if (shown) {
        expect(tester.getTopLeft(visibleTitle).dy, greaterThanOrEqualTo(statusBarHeight),
            reason: 'The title should be under the status bar, not behind it');
      }
    }

    testWidgets('Should hide the title and the tabs while going down, and show them on the way up', (tester) async {
      await openSavedScreenWithManyPosts(tester);
      expectTitleAndTabs(tester, shown: true, reason: 'should show when the page opens');

      await dragVertically(tester, from: middleOfPosts, by: -250);
      await dragVertically(tester, from: middleOfPosts, by: -250);
      expectTitleAndTabs(tester, shown: false, reason: 'should leave the room to the posts');

      await dragVertically(tester, from: middleOfPosts, by: 100);
      expectTitleAndTabs(tester, shown: true, reason: 'should be back on the way up');
      expect(tester.widget<SavedScreen>(find.byType(SavedScreen)).scrollController.offset, greaterThan(0),
          reason: 'They should be back before the top of the page');
    });

    testWidgets('Should move the title and the tabs together', (tester) async {
      double gap() =>
          tester.getTopLeft(find.byType(ChoiceChip).first).dy - tester.getTopLeft(find.text('Saved')).dy;
      await openSavedScreenWithManyPosts(tester);
      final gapAtRest = gap();
      final tabsAtRest = tester.getTopLeft(find.byType(ChoiceChip).first).dy;

      final finger = await tester.startGesture(middleOfPosts);
      await finger.moveBy(const Offset(0, -30));
      await finger.moveBy(const Offset(0, -30));
      await tester.pump();

      expect(tester.getTopLeft(find.byType(ChoiceChip).first).dy, lessThan(tabsAtRest),
          reason: 'The tabs should follow the finger');
      expect(gap(), gapAtRest, reason: 'The title should move with the tabs');
      await finger.up();
      await pumpSnap(tester);
    });

    testWidgets('Should bring back the tabs pushed up by a drag on them', (tester) async {
      await openSavedScreenWithManyPosts(tester);

      await dragVertically(tester, from: tester.getCenter(visibleTabs.first), by: -140);
      expectTitleAndTabs(tester, shown: false, reason: 'should follow the finger');

      await dragVertically(tester, from: middleOfPosts, by: 80);
      expectTitleAndTabs(tester, shown: true, reason: 'should never stay stuck behind the status bar');
    });

    testWidgets('Should open a tab on its first post, not hidden by the title and the tabs', (tester) async {
      await openSavedScreenWithManyPosts(tester);
      await dragVertically(tester, from: middleOfPosts, by: -250);
      await dragVertically(tester, from: middleOfPosts, by: -250);
      await dragVertically(tester, from: middleOfPosts, by: 40);

      await tester.tap(find.text('Dogs'));
      await pumpSnap(tester);

      final bottomOfTabs = tester.getBottomLeft(visibleTabs.first).dy;
      expect(tester.getTopLeft(find.byType(SavedTweetTile).first).dy, greaterThanOrEqualTo(bottomOfTabs),
          reason: 'The first post of the folder should start below the tabs');
    });

    testWidgets('Should keep the place of the user until the results change', (tester) async {
      double scrolled() => tester.widget<SavedScreen>(find.byType(SavedScreen)).scrollController.offset;
      SavedTweetTile firstShown() => tester
          .widgetList<SavedTweetTile>(find.byType(SavedTweetTile))
          .firstWhere((tile) => tester.getBottomLeft(find.byWidget(tile)).dy > middleOfPosts.dy);
      await openSavedScreenWithManyPosts(tester);
      await dragVertically(tester, from: middleOfPosts, by: -250);
      await dragVertically(tester, from: middleOfPosts, by: -250);
      await dragVertically(tester, from: middleOfPosts, by: 40);
      final before = firstShown().id;

      await _openSearch(tester);
      await pumpSnap(tester);
      expect(firstShown().id, before, reason: 'Opening the search should not lose the place of the user');
      await tester.enterText(find.byType(SearchField), ' ');
      await pumpSnap(tester);
      expect(firstShown().id, before, reason: 'A space searches for nothing');

      await tester.enterText(find.byType(SearchField), 'quax_tests');
      await pumpSnap(tester);
      expect(scrolled(), 0, reason: 'New results should show from the top');
      expect(tester.getTopLeft(find.byType(SavedTweetTile).first).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(visibleTabs.first).dy),
          reason: 'The first result should start below the tabs');
    });

    testWidgets('Should still refresh the posts with a pull', (tester) async {
      await openSavedScreenWithManyPosts(tester);
      await tester.runAsync(() async => (await Repository.writable()).delete(tableSavedTweet));

      await dragVertically(tester, from: middleOfPosts, by: 250);

      await pumpUntil(tester, () => find.byType(SavedTweetTile).evaluate().isEmpty,
          reason: 'The pull should read the saved posts again');
    });
  });
}
