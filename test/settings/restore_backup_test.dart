import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/import_data_model.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/settings/_data.dart';
import 'package:quax/settings/backup_part.dart';
import 'package:quax/settings/import_screen.dart';
import 'package:quax/settings/encrypted_accounts.dart';
import 'package:quax/subscriptions/users_model.dart';

import '../client/fresh_accounts.dart';
import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart' show account, pumpUntilFound, pumpUntilGone;
import '../ui/pump_app.dart';

File backupFile(
        {Map<String, dynamic>? settings,
        List<Subscription>? subscriptions,
        List<SubscriptionGroup>? groups,
        List<SavedTweet>? tweets,
        List<SavedTweetFolder>? folders,
        List<Account>? plainAccounts,
        Map<String, dynamic>? encryptedAccounts}) =>
    File('${Directory.systemTemp.createTempSync('quax-backup').path}/backup.json')
      ..writeAsStringSync(
        jsonEncode(
          SettingsData(
            settings: settings,
            subscriptions: subscriptions,
            subscriptionGroups: groups,
            subscriptionGroupMembers: null,
            tweets: tweets,
            savedTweetFolders: folders,
            likedTweets: null,
            plainAccounts: plainAccounts,
            encryptedAccounts: encryptedAccounts,
          ).toJson(),
        ),
      );

Future<void> importFromFile(BuildContext context, File file, [ImportModes modes = const {}]) =>
    restoreBackup(context, SettingsData.fromJson(jsonDecode(file.readAsStringSync())), modes);

Future<List<Object?>> _column(String table, String column) async =>
    [for (final row in await (await Repository.writable()).query(table, orderBy: column)) row[column]];

/// Makes the user pick [file] in the file picker.
void _mockPickedFile(WidgetTester tester, File file) {
  const dialog = MethodChannel('flutter_file_dialog');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(dialog, (_) async => file.path);
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(dialog, null));
}

/// Pumps [body] under the models a restore reloads, and gives them to [onModels] as they are created.
Future<void> pumpRestorer(WidgetTester tester, Widget body,
        {void Function(SubscriptionsModel subscriptions, SavedTweetModel savedTweets)? onModels}) =>
    pumpInApp(
      tester,
      body,
      prefs: subscriptionPrefDefaults,
      aboveApp: (app) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ImportDataModel()),
          Provider(create: (c) => GroupsModel(PrefService.of(c, listen: false))),
          Provider(create: (_) => SavedTweetModel()),
          Provider(
            lazy: false,
            create: (c) {
              final subscriptions = SubscriptionsModel(PrefService.of(c, listen: false), c.read<GroupsModel>());
              onModels?.call(subscriptions, c.read<SavedTweetModel>());
              return subscriptions;
            },
          ),
          Provider(create: (_) => SavedTweetFolderModel()),
          Provider(create: (_) => LikedTweetModel()),
        ],
        child: app,
      ),
    );

void main() {
  useFreshDatabase();
  useFreshAccounts();

  testWidgets('Should show the restored subscriptions in the restored order, even when the page that started the '
      'restore closes before it ends', (tester) async {
    late SubscriptionsModel subscriptions;
    final olderAccount = UserSubscription.fromMap({
      ...flutterDev.toMap(),
      'id': 'older',
      'name': 'Zed',
      'created_at': '2020-01-01 00:00:00',
    });
    final backup = backupFile(
      settings: {optionSubscriptionOrderByField: 'created_at'},
      subscriptions: [flutterDev, olderAccount],
    );
    await pumpRestorer(tester, const Text('onboarding'), onModels: (model, _) => subscriptions = model);

    final context = tester.element(find.text('onboarding'));
    late Future<void> restoring;
    await tester.runAsync(() async {
      // The app has shown the subscriptions, in its own order, before the backup is restored
      await subscriptions.reloadSubscriptions();
      restoring = importFromFile(context, backup);
    });
    // The restore can outlive the page that started it
    await pumpInApp(tester, const Text('home'), aboveApp: (app) => app, settle: false);
    await tester.runAsync(() => restoring);

    expect(subscriptions.state.map((s) => s.id), [
      olderAccount.id,
      flutterDev.id,
    ], reason: 'The restored subscriptions should show without restarting the app, sorted as the backup says');
  });

  testWidgets('Should list the saved posts of two backups by the date they were first saved', (tester) async {
    late SavedTweetModel savedTweets;
    SavedTweet saved(String id, String savedAt) =>
        SavedTweet(id: id, user: 'dogs', content: '{}', savedAt: DateTime.parse(savedAt));
    final earlier = backupFile(tweets: [saved('first', '2026-01-01T10:00:00Z'), saved('third', '2026-03-01T10:00:00Z')]);
    final later = backupFile(tweets: [saved('second', '2026-02-01T10:00:00Z'), saved('third', '2026-04-01T10:00:00Z')]);
    await pumpRestorer(tester, const Text('saved'), onModels: (_, model) => savedTweets = model);

    final context = tester.element(find.text('saved'));
    await tester.runAsync(() async {
      await importFromFile(context, earlier);
      await importFromFile(context, later);
    });

    expect(savedTweets.state.map((tweet) => tweet.id), ['third', 'second', 'first'],
        reason: 'The saved posts should show without restarting the app, newest save first, by the date each was '
            'saved and not by when its backup was imported');
    expect(savedTweets.state.first.savedAt, DateTime.utc(2026, 3, 1, 10),
        reason: 'A post found in both backups should keep the date it was first saved');
  });

  testWidgets('Should put a post in its folders of every backup restored', (tester) async {
    late SavedTweetModel savedTweets;
    File backupIn(Set<String> folderIds) =>
        backupFile(tweets: [SavedTweet(id: 'post', user: 'dogs', content: '{}', folderIds: folderIds)]);
    final backups = [backupIn({'cats', 'dogs'}), backupIn({'dogs', 'birds'})];
    await pumpRestorer(tester, const Text('saved'), onModels: (_, model) => savedTweets = model);

    final context = tester.element(find.text('saved'));
    await tester.runAsync(() async {
      for (final backup in backups) {
        await importFromFile(context, backup);
      }
    });

    expect(savedTweets.folderIdsOf('post'), {'cats', 'dogs', 'birds'},
        reason: 'Restoring a backup should add the post to its folders, without taking it out of the others');
  });

  group('A backup with encrypted accounts', () {
    final account = Account(id: 'a1', authHeader: '{"Cookie":"auth_token=secret"}', screenName: 'me');
    late SubscriptionsModel subscriptions;
    late Future<void> restoring;

    /// Starts restoring a backup of [encryptedAccounts], and waits for the password dialog.
    Future<void> startRestoringBackup(WidgetTester tester, Map<String, dynamic> encryptedAccounts) async {
      final backup = backupFile(subscriptions: [flutterDev], encryptedAccounts: encryptedAccounts);
      await pumpRestorer(tester, const Text('settings'), onModels: (model, _) => subscriptions = model);
      await tester.runAsync(() async {
        restoring = importFromFile(tester.element(find.text('settings')), backup);
      });
      await pumpUntilFound(tester, find.text('Encrypted accounts'));
    }

    /// Starts restoring a backup of [account] encrypted with "correct horse", and waits for the password dialog.
    Future<void> startRestoring(WidgetTester tester) async {
      final encrypted = await tester.runAsync(() => encryptAccounts([account], 'correct horse'));
      await startRestoringBackup(tester, encrypted!.toJson());
    }

    Future<void> submitPassword(WidgetTester tester, String password) async {
      await tester.enterText(find.byType(TextField), password);
      await tester.tap(find.text('Import'));
      await tester.pump();
    }

    testWidgets('Should restore the accounts once the right password is entered', (tester) async {
      await startRestoring(tester);

      await submitPassword(tester, 'wrong horse');
      await pumpUntilFound(tester, find.text('Wrong password'));
      await submitPassword(tester, 'correct horse');
      await pumpUntilGone(tester, find.text('Encrypted accounts'));
      await tester.runAsync(() => restoring);

      final accounts = await tester.runAsync(getAccounts);
      expect(accounts!.single.authHeader, account.authHeader,
          reason: 'After a wrong password, the right one should still log the user in on the new device');
    });

    testWidgets('Should restore the rest of the backup when the accounts are skipped', (tester) async {
      await startRestoring(tester);

      await tester.tap(find.text('Skip accounts'));
      await tester.pump();
      await tester.runAsync(() => restoring);

      expect(await tester.runAsync(getAccounts), isEmpty,
          reason: 'A user who lost the password should not be stuck: the accounts are left out');
      expect(subscriptions.state.map((s) => s.id), [flutterDev.id],
          reason: 'Skipping the accounts should still restore everything else in the backup');
    });

    testWidgets('Should let the user skip the accounts of a backup that asks for too much memory', (tester) async {
      final encrypted = await tester.runAsync(() => encryptAccounts([account], 'correct horse'));
      final json = encrypted!.toJson();
      await startRestoringBackup(tester, {
        ...json,
        'kdf': {...json['kdf'], 'memory': 1 << 30}
      });

      await submitPassword(tester, 'correct horse');
      await pumpUntilFound(tester, find.text('The accounts of this backup cannot be read'));
      await tester.tap(find.text('Skip accounts'));
      await tester.pump();
      await tester.runAsync(() => restoring);

      expect(subscriptions.state.map((s) => s.id), [flutterDev.id],
          reason: 'A backup anyone could have edited must neither freeze the app nor stop the rest from restoring');
    });
  });

  testWidgets('Should not mark the onboarding as done when a backup is restored', (tester) async {
    final backup = backupFile(settings: {optionOnboardingDone: true}, subscriptions: [flutterDev]);
    await pumpRestorer(tester, const Text('onboarding'));
    final context = tester.element(find.text('onboarding'));
    final prefs = PrefService.of(context, listen: false);

    await tester.runAsync(() async {
      await prefs.set(optionOnboardingDone, false);
      await importFromFile(context, backup);
    });

    expect(prefs.get<bool>(optionOnboardingDone), isFalse,
        reason: 'Restoring a backup should not mark the onboarding as done: the home page would replace it before the '
            'rest of the backup is written');
  });

  testWidgets('Should turn the disabled media of an old backup into the data saver', (tester) async {
    final backup = backupFile(settings: {optionImageQuality: 'disabled'});
    await pumpRestorer(tester, const Text('settings'));
    final context = tester.element(find.text('settings'));
    final prefs = PrefService.of(context, listen: false);

    await tester.runAsync(() async {
      await prefs.set(optionMediaQualitySplitMigrated, true);
      await importFromFile(context, backup);
    });

    expect(prefs.get<String>(optionImageQuality), 'large', reason: 'Disabled is not an image quality anymore');
    expect(prefs.get<bool>(optionMediaDisableAutoload), isTrue, reason: 'The media should still not load by themselves');
  });

  testWidgets('Should keep the media settings of a recent backup', (tester) async {
    final settings = {
      optionMediaQualitySplitMigrated: true,
      optionImageQuality: 'small',
      optionMediaVideoQuality: 'large',
      optionMediaDisableAutoload: true,
    };
    final backup = backupFile(settings: settings);
    await pumpRestorer(tester, const Text('settings'));
    final context = tester.element(find.text('settings'));
    final prefs = PrefService.of(context, listen: false);

    await tester.runAsync(() => importFromFile(context, backup));

    expect({for (final key in settings.keys) key: prefs.get<Object>(key)}, settings,
        reason: 'The images and the videos already have their own quality in this backup');
  });

  testWidgets('Should keep the position in the feed of a group already on the phone', (tester) async {
    final group = SubscriptionGroup(
        id: 'news', name: 'News', icon: defaultGroupIcon, color: null, numberOfMembers: 0, createdAt: DateTime(2026));
    final renamed = SubscriptionGroup.fromMap({...group.toMap(), 'name': 'World news', 'include_replies': 0});
    await pumpRestorer(tester, const Text('settings'));
    final context = tester.element(find.text('settings'));

    final rows = await tester.runAsync(() async {
      await importFromFile(context, backupFile(groups: [group]));
      final database = await Repository.writable();
      await storeFeedPosition(database, group.id, 'post');
      await importFromFile(context, backupFile(groups: [renamed]));
      return database.query(tableSubscriptionGroup, where: 'id = ?', whereArgs: [group.id]);
    });

    expect(rows!.single['feed_position'], 'post', reason: 'The feed should still open where the user left it');
    expect(rows.single['name'], 'World news', reason: 'The rest of the group should come from the backup');
    expect(rows.single['include_replies'], 0, reason: 'The filters of the group should come from the backup');
  });

  testWidgets('Should restore the accounts of a backup made before they were encrypted', (tester) async {
    final account = Account(id: 'a1', authHeader: '{"Cookie":"auth_token=secret"}', screenName: 'me');
    final backup = backupFile(plainAccounts: [account]);
    await pumpRestorer(tester, const Text('settings'));

    await tester.runAsync(() => importFromFile(tester.element(find.text('settings')), backup));

    final accounts = await tester.runAsync(getAccounts);
    expect(accounts!.single.authHeader, account.authHeader,
        reason: 'Older backups hold the accounts unencrypted, and should still log the user in without a password');
  });

  testWidgets('Should say when the picked file cannot be imported', (tester) async {
    final notABackup = File('${Directory.systemTemp.createTempSync('quax-backup').path}/photo.json')
      ..writeAsStringSync('not a backup');
    _mockPickedFile(tester, notABackup);
    await pumpRestorer(tester, const SettingsDataFragment());

    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();

    expect(find.text('Unable to import'), findsOneWidget,
        reason: 'Without a message, the user would think that the backup was restored');
  });

  group('Importing on a phone that already has data', () {
    SubscriptionGroup group(String id) => SubscriptionGroup(
        id: id, name: id, icon: defaultGroupIcon, color: null, numberOfMembers: 0, createdAt: DateTime(2026));
    final search = SearchSubscription(id: followingFeedId, createdAt: DateTime(2026));
    final onPhone = backupFile(
      subscriptions: [account('cats'), search],
      groups: [group('pets')],
      tweets: [SavedTweet(id: 'post', user: 'cats', content: '{}', folderIds: const {'reading'}, savedAt: DateTime(2026))],
      folders: [SavedTweetFolder(id: 'reading', name: 'Reading', position: 0, createdAt: DateTime(2026))],
    );

    Future<BuildContext> pumpPhone(WidgetTester tester, [Widget body = const SizedBox()]) async {
      await pumpRestorer(tester, body);
      final context = tester.element(find.byWidget(body));
      await tester.runAsync(() => importFromFile(context, onPhone));
      if (context.mounted) ScaffoldMessenger.of(context).clearSnackBars();
      await tester.pumpAndSettle();
      return context;
    }

    testWidgets('Should skip, merge or replace each part as the user chose', (tester) async {
      final context = await pumpPhone(tester);
      final backup = backupFile(
          settings: {optionLocale: 'de'}, subscriptions: [account('dogs')], groups: [group('zoo')], folders: []);

      await tester.runAsync(() async {
        await importFromFile(context, backup, {
          BackupPart.settings: ImportMode.skip,
          BackupPart.subscriptions: ImportMode.merge,
          BackupPart.groups: ImportMode.replace,
        });

        expect(await _column(tableSubscription, 'id'), unorderedEquals([account('cats').id, account('dogs').id]),
            reason: 'The merged subscription should join the one on the phone');
        expect(await _column(tableSubscriptionGroup, 'id'), [followingFeedId, 'zoo'],
            reason: 'The groups should be those of the backup, and the main feed should stay');
      });
      if (!context.mounted) return;
      expect(PrefService.of(context, listen: false).get<String>(optionLocale), isNot('de'),
          reason: 'The skipped settings should stay as they were');
    });

    testWidgets('Should replace the subscriptions, except the kinds an old backup does not know', (tester) async {
      final context = await pumpPhone(tester);
      final oldBackup = SettingsData.fromJson({'subscriptions': <Object>[]});

      await tester.runAsync(() async {
        await restoreBackup(context, oldBackup, {BackupPart.subscriptions: ImportMode.replace});
        expect(await _column(tableSubscription, 'id'), isEmpty, reason: 'The backup holds no account');
        expect(await _column(tableSearchSubscription, 'id'), [search.id],
            reason: 'The backup says nothing of the searches, so they should not be lost');

        if (!context.mounted) return;
        await importFromFile(context, backupFile(subscriptions: []), {BackupPart.subscriptions: ImportMode.replace});
        expect(await _column(tableSearchSubscription, 'id'), isEmpty,
            reason: 'The backup holds no search, even one with the id of the main feed');
      });
    });

    final work = SavedTweetFolder(id: 'work', name: 'Work', position: 1, createdAt: DateTime(2026));
    final postInWork =
        SavedTweet(id: 'post', user: 'cats', content: '{}', folderIds: const {'work'}, savedAt: DateTime(2026));

    testWidgets('Should take the saved posts out of the folders that are gone only', (tester) async {
      final context = await pumpPhone(tester);

      await tester.runAsync(() async {
        await importFromFile(context, backupFile(tweets: [postInWork]));
        if (!context.mounted) return;
        await importFromFile(context, backupFile(folders: [work]), {BackupPart.savedFolders: ImportMode.replace});

        expect(await _column(tableSavedTweet, 'id'), ['post'], reason: 'The post should stay saved');
        expect(await _column(tableSavedTweetFolderMember, 'folder_id'), ['work'],
            reason: 'The post should leave the folder that is gone, and stay in the one of the backup');
      });
    });

    testWidgets('Should take the folders of the saved posts from the backup that replaces them', (tester) async {
      final context = await pumpPhone(tester);

      await tester.runAsync(() async {
        await importFromFile(
            context, backupFile(tweets: [postInWork], folders: [work]), {BackupPart.savedPosts: ImportMode.replace});

        expect(await _column(tableSavedTweetFolderMember, 'folder_id'), ['work'],
            reason: 'The post should leave the folder it was in before it was replaced');
      });
    });

    testWidgets('Should keep the folder of a post merged before the folders', (tester) async {
      final context = await pumpPhone(tester);

      await tester.runAsync(() async {
        await importFromFile(context, backupFile(tweets: [postInWork]));

        expect(await _column(tableSavedTweetFolderMember, 'folder_id'), ['reading', 'work'],
            reason: 'The folders can come later, from another backup');

        if (!context.mounted) return;
        await importFromFile(context, backupFile(subscriptions: []), {BackupPart.subscriptions: ImportMode.replace});
        expect(await _column(tableSavedTweetFolderMember, 'folder_id'), ['reading', 'work'],
            reason: 'Replacing the subscriptions should not touch the folders of the saved posts');

        if (!context.mounted) return;
        await importFromFile(context, backupFile(tweets: [postInWork]), {BackupPart.savedPosts: ImportMode.replace});
        expect(await _column(tableSavedTweetFolderMember, 'folder_id'), ['work'],
            reason: 'The folders of the replaced posts can come later too');
      });
    });

    testWidgets('Should import what the page says, and nothing when the user goes back', (tester) async {
      _mockPickedFile(tester, backupFile(subscriptions: [account('dogs')]));
      await pumpPhone(tester, const SettingsDataFragment());
      Future<List<Object?>> subscriptions() async =>
          (await tester.runAsync(() => _column(tableSubscription, 'id')))!;

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(await subscriptions(), [account('cats').id], reason: 'Going back should leave the phone as it was');

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull,
          reason: 'There is nothing to import when everything is skipped');
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import'));
      await pumpUntilFound(tester, find.text('Data imported successfully'));
      expect(await subscriptions(), [account('dogs').id], reason: 'The subscriptions should be those of the backup');
    });
  });
}
