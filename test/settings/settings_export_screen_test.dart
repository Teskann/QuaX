import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/settings/_data.dart';
import 'package:quax/settings/settings_export_screen.dart';

import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart';
import '../ui/pump_app.dart';

CheckboxListTile _row(WidgetTester tester, String title) => tester.widget(find.widgetWithText(CheckboxListTile, title));

Future<void> _tap(WidgetTester tester, String title) async {
  await tester.tap(find.widgetWithText(CheckboxListTile, title));
  await tester.pump();
}

/// Taps the export button and reads the file the user saves.
Future<SettingsData> _exportedFile(WidgetTester tester) async {
  const dialog = MethodChannel('flutter_file_dialog');
  Uint8List? bytes;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(dialog, (call) async {
    bytes = (call.arguments as Map)['data'] as Uint8List;
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(dialog, null));
  await tester.tap(find.byType(FilledButton));
  await pumpUntil(
    tester,
    () => bytes != null,
    reason: 'The file should be saved',
    // The export reads every table one after the other
    timeout: const Duration(seconds: 30),
  );
  return SettingsData.fromJson(jsonDecode(utf8.decode(bytes!)));
}

Future<void> _openWithData(WidgetTester tester) async {
  await tester.runAsync(() async {
    final dogs = account('dogs');
    await follow([dogs]);
    await GroupsModel(PrefServiceCache()).saveGroup(
      GroupDraft(id: null, name: 'Pets', icon: defaultGroupIcon, color: null, members: {refOf(dogs)}),
      'Pets',
    );
    final folder = await SavedTweetFolderModel().createFolder('Reading');
    await SavedTweetModel().saveToFolder('1', 'dogs', const {'id_str': '1'}, folder.id);
    await LikedTweetModel().likeTweet('2', 'dogs', const {'id_str': '2'});
  });
  await pumpInApp(
    tester,
    const SettingsExportScreen(),
    prefs: {...subscriptionPrefDefaults, 'theme.mode': 'dark'},
    settle: false,
    aboveApp: (app) => withSubscriptionModels()(
      MultiProvider(
        providers: [
          Provider(create: (_) => SavedTweetModel()),
          Provider(create: (_) => SavedTweetFolderModel()),
          Provider(create: (_) => LikedTweetModel()),
        ],
        child: app,
      ),
    ),
  );
}

void main() {
  useFreshDatabase();

  testWidgets('Should export only once something is picked', (tester) async {
    await pumpInApp(tester, const SettingsExportScreen());
    FilledButton button() => tester.widget(find.byType(FilledButton));

    expect(button().onPressed, isNull, reason: 'There is nothing to export yet');
    await _tap(tester, 'Settings');
    expect(button().onPressed, isNotNull, reason: 'The settings are picked');
  });

  testWidgets('Should offer the members of the groups only with the groups and the subscriptions', (tester) async {
    await pumpInApp(tester, const SettingsExportScreen());

    await _tap(tester, 'Groups');
    expect(_row(tester, 'Group members').onChanged, isNull, reason: 'The subscriptions are not picked');

    await _tap(tester, 'Subscriptions');
    await _tap(tester, 'Group members');
    expect(_row(tester, 'Group members').value, isTrue, reason: 'Both are picked, so the members can be too');

    await _tap(tester, 'Subscriptions');
    expect(_row(tester, 'Group members').value, isFalse, reason: 'The members go with the subscriptions');
  });

  testWidgets('Should write everything that is picked in the file', (tester) async {
    await _openWithData(tester);
    for (final title in [
      'Settings',
      'Subscriptions',
      'Groups',
      'Group members',
      'Saved posts',
      'Folders of saved posts',
      'Liked posts',
    ]) {
      await _tap(tester, title);
    }
    final file = await _exportedFile(tester);

    expect(file.settings?['theme.mode'], 'dark', reason: 'The settings are picked');
    expect(file.subscriptions?.single.name, 'dogs', reason: 'The subscriptions are picked');
    expect(file.subscriptionGroups?.single.name, 'Pets', reason: 'The groups are picked');
    expect(file.subscriptionGroupMembers, hasLength(1), reason: 'The members of the groups are picked');
    expect(file.tweets?.single.id, '1', reason: 'The saved posts are picked');
    expect(file.savedTweetFolders?.single.name, 'Reading', reason: 'The folders are picked');
    expect(file.tweets?.single.folderIds, {file.savedTweetFolders?.single.id},
        reason: 'The saved posts should go back to their folders');
    expect(file.likedTweets?.single.id, '2', reason: 'The liked posts are picked');
    expect(file.encryptedAccounts, isNull, reason: 'The accounts are not picked');
  });

  testWidgets('Should leave out of the file what is not picked', (tester) async {
    await _openWithData(tester);
    await _tap(tester, 'Liked posts');
    final file = await _exportedFile(tester);

    expect(file.likedTweets?.single.id, '2', reason: 'The liked posts are picked');
    expect(
      [
        file.settings,
        file.subscriptions,
        file.subscriptionGroups,
        file.subscriptionGroupMembers,
        file.tweets,
        file.savedTweetFolders,
        file.encryptedAccounts,
      ],
      everyElement(isNull),
      reason: 'Only the liked posts are picked',
    );
  });

  testWidgets('Should save no file when the saved posts cannot be read', (tester) async {
    await _openWithData(tester);
    const dialog = MethodChannel('flutter_file_dialog');
    var saved = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(dialog, (_) async {
      saved = true;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(dialog, null));
    Future<void> rename(String from, String to) async =>
        (await Repository.writable()).execute('ALTER TABLE $from RENAME TO $to');
    await tester.runAsync(() => rename(tableSavedTweet, 'unreadable'));

    await _tap(tester, 'Saved posts');
    await tester.tap(find.byType(FilledButton));
    await pumpUntil(
      tester,
      () => saved || find.byType(SnackBar).evaluate().isNotEmpty,
      reason: 'The export should end',
      timeout: const Duration(seconds: 30),
    );
    await tester.runAsync(() => rename('unreadable', tableSavedTweet));

    expect(saved, isFalse, reason: 'A backup without the saved posts would make the user lose them');
    expect(find.text('Something broke in QuaX.'), findsOneWidget, reason: 'The user should know that nothing was saved');
  });
}
