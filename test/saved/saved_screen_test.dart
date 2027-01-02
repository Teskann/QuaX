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
import 'package:quax/ui/errors.dart';

import '../fixtures.dart';
import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart' show pumpUntil, pumpUntilFound, pumpUntilGone;
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';

Finder get _selectedTab => find.byWidgetPredicate((widget) => widget is ChoiceChip && widget.selected);

String? _openTab(WidgetTester tester) => (tester.widget<ChoiceChip>(_selectedTab).label as Text).data;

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
      withAppModels(SavedScreen(scrollController: ScrollController())),
      settle: false,
      prefs: prefs,
      aboveApp: (app) => Provider<SavedTweetFolderModel>.value(value: folders, child: app),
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

  Iterable<String> shownPosts(WidgetTester tester) =>
      tester.widgetList<SavedTweetTile>(find.byType(SavedTweetTile)).map((tile) => tile.id);

  testWidgets('Should show a post in each of its folders, and not in "Unfiled"', (tester) async {
    await savePosts(tester, {'of both': ['cats', 'dogs']});
    await _openSavedScreen(tester);
    await pumpUntilFound(tester, find.byType(SavedTweetTile));

    for (final (tab, posts) in [('Cats', ['of both']), ('Dogs', ['of both']), ('Unfiled', <String>[])]) {
      await tester.tap(find.widgetWithText(ChoiceChip, tab));
      await tester.pump();
      expect(shownPosts(tester), posts, reason: 'The tab "$tab" should follow the folders of the post');
    }
  });

  testWidgets('Should show a post in "Unfiled" while its folder is not restored', (tester) async {
    await savePosts(tester, {'restored alone': ['restored later']});
    await _openSavedScreen(tester);
    await pumpUntilFound(tester, find.byType(SavedTweetTile));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Unfiled'));
    await tester.pump();

    expect(shownPosts(tester), ['restored alone'], reason: 'The post would otherwise show in no tab but "All"');
  });

  testWidgets('Should open on the folder the user put first', (tester) async {
    await savePosts(tester, {'of dogs': ['dogs'], 'unfiled': []});

    await _openSavedScreen(tester, prefs: dogsFirst);
    await pumpUntilFound(tester, find.byType(SavedTweetTile));

    expect(_openTab(tester), 'Dogs', reason: 'The first tab of Manage folders is the one to open on');
    expect(shownPosts(tester), ['of dogs'],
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

    testWidgets('Should still refresh the posts with a pull', (tester) async {
      await openSavedScreenWithManyPosts(tester);
      await tester.runAsync(() async => (await Repository.writable()).delete(tableSavedTweet));

      await dragVertically(tester, from: middleOfPosts, by: 250);

      await pumpUntil(tester, () => find.byType(SavedTweetTile).evaluate().isEmpty,
          reason: 'The pull should read the saved posts again');
    });
  });
}
