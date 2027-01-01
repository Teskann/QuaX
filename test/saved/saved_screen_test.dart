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
import '../subscriptions/fixtures.dart' show pumpUntilFound, pumpUntilGone;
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
}
