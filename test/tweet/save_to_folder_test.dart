import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';

import '../fixtures.dart';
import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart' show pumpUntilFound;
import '../ui/fake_images.dart';
import 'pump_tweets.dart';

class _CountingFolders extends SavedTweetFolderModel {
  int listed = 0;

  @override
  Future<void> listFolders() async => listed++;
}

const _postId = '2095921351106146703';

Finder _folderRow(String folder, {required bool checked}) => find.byWidgetPredicate(
    (widget) => widget is CheckboxListTile && (widget.title as Text).data == folder && widget.value == checked);

Future<void> _check(WidgetTester tester, String folder) async {
  await tester.tap(_folderRow(folder, checked: false));
  await pumpUntilFound(tester, _folderRow(folder, checked: true));
}

Future<void> _uncheck(WidgetTester tester, String folder) async {
  await tester.tap(_folderRow(folder, checked: true));
  await pumpUntilFound(tester, _folderRow(folder, checked: false));
}

/// Opens the folder picker of a post that is not saved, with the folders Cats and Dogs.
Future<SavedTweetModel> _openPicker(WidgetTester tester) async {
  final folders = SavedTweetFolderModel();
  await tester.runAsync(() async {
    await folders.createFolder('Cats');
    await folders.createFolder('Dogs');
  });
  await pumpChains(tester, Twitter.parseTweetDetail(fixture('TweetDetail', _postId).body).chains,
      aboveApp: (app) => Provider<SavedTweetFolderModel>.value(value: folders, child: app));
  final button = find.descendant(of: tweetTile(_postId), matching: find.byIcon(Icons.bookmark_border)).first;
  final saved = tester.element(button).read<SavedTweetModel>();
  await tester.longPress(button);
  await pumpUntilFound(tester, find.text('Cats'));
  await tester.pump(const Duration(seconds: 1));
  return saved;
}

void main() {
  useFreshDatabase();
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('Should open the folder picker on a long press of the save button of a post', (tester) async {
    final folders = _CountingFolders();
    await pumpChains(tester, Twitter.parseTweetDetail(fixture('TweetDetail', _postId).body).chains,
        aboveApp: (app) => Provider<SavedTweetFolderModel>.value(value: folders, child: app));

    await tester.longPress(find.byIcon(Icons.bookmark_border).first);
    await tester.pump();

    expect(folders.listed, 1,
        reason: 'A long press on the save button files the post in a folder');
  });

  testWidgets('Should save a post in each folder checked, without closing the picker', (tester) async {
    final saved = await _openPicker(tester);

    expect(saved.isSaved(_postId), isFalse, reason: 'Opening the picker should not save the post');
    await _check(tester, 'Cats');
    await _check(tester, 'Dogs');

    expect(_folderRow('Cats', checked: true), findsOneWidget,
        reason: 'Picking a second folder should not uncheck the first one');
    expect(saved.state.map((post) => post.id), [_postId], reason: 'The post should be stored once');
    expect(saved.folderIdsOf(_postId), hasLength(2), reason: 'The post should be in both folders');
  });

  testWidgets('Should take a post out of a folder unchecked, and keep it saved', (tester) async {
    final saved = await _openPicker(tester);

    await _check(tester, 'Cats');
    await _uncheck(tester, 'Cats');

    expect(saved.folderIdsOf(_postId), isEmpty, reason: 'The post should have left the folder');
    expect(saved.isSaved(_postId), isTrue, reason: 'A post without folder should stay saved, as unfiled');
  });

  testWidgets('Should check the folder created from the picker', (tester) async {
    final saved = await _openPicker(tester);

    await tester.tap(find.text('Create new folder'));
    await pumpUntilFound(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Birds');
    await tester.tap(find.text('Create'));
    await pumpUntilFound(tester, _folderRow('Birds', checked: true));

    expect(saved.folderIdsOf(_postId), hasLength(1), reason: 'The folder is created to put the post in it');
  });
}
