import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';
import 'package:quax/group/refresh/refresh_interval.dart';
import 'package:quax/settings/_posts.dart';
import 'package:quax/tweet/tweet_actions.dart';

import '../ui/pump_app.dart';

void main() {
  testWidgets('Should turn the auto-refresh of the feed off from the settings', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpInApp(
      tester,
      const SettingsPostsFragment(),
      prefs: {optionTweetActions: defaultTweetActions.encode(), optionFeedAutoRefreshMinutes: defaultRefreshMinutes},
    );
    expect(find.text('1 min'), findsOneWidget, reason: 'The row shows the current interval');

    await tester.tap(find.text('Auto-refresh the feed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Never'));
    await tester.pumpAndSettle();

    final prefs = PrefService.of(tester.element(find.byType(SettingsPostsFragment)), listen: false);
    expect(refreshIntervalOf(prefs.get<int>(optionFeedAutoRefreshMinutes)!), isNull, reason: 'Never stops the loop');
    expect(find.text('Never'), findsOneWidget, reason: 'The row shows the new choice');
  });

  test('Should offer no interval under the one that gets accounts suspended', () {
    expect(
      refreshIntervalMinutes.map(refreshIntervalOf),
      everyElement(greaterThanOrEqualTo(normalRhythmFloor)),
      reason: 'X suspends the accounts that search more often than every minute',
    );
  });
}
