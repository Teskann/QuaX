import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/settings/settings_export_screen.dart';

import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart';
import '../ui/pump_app.dart';

void main() {
  useFreshDatabase();

  testWidgets('Should save no file when the saved posts cannot be read', (tester) async {
    await pumpInApp(
      tester,
      const SettingsExportScreen(),
      prefs: subscriptionPrefDefaults,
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

    await tester.tap(find.byType(CheckboxListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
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
