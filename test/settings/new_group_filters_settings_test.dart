import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/settings/_posts.dart';

import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart';
import '../ui/pump_app.dart';

Future<void> _openFilters(WidgetTester tester) async {
  useTallScreen(tester);
  await pumpInApp(
    tester,
    const SettingsPostsFragment(),
    prefs: {...subscriptionPrefDefaults, ...newGroupsPrefDefaults, optionTweetActions: ''},
    aboveApp: withSubscriptionModels(),
  );
  // The database only answers in runAsync
  await tester.runAsync(() => _groups(tester).reloadGroups());
  await tester.tap(find.text('Filters of new groups'));
  await tester.pumpAndSettle();
}

GroupsModel _groups(WidgetTester tester) =>
    Provider.of<GroupsModel>(tester.element(find.byType(SettingsPostsFragment)), listen: false);

void main() {
  useFreshDatabase();

  for (final (label, switched, other) in [
    ('Include replies', optionNewGroupsIncludeReplies, optionNewGroupsIncludeRetweets),
    ('Include reposts', optionNewGroupsIncludeRetweets, optionNewGroupsIncludeReplies),
  ]) {
    testWidgets('Should store only the filter switched off: $label', (tester) async {
      await _openFilters(tester);

      await tester.tap(find.text(label));
      await tester.pumpAndSettle();

      final prefs = PrefService.of(tester.element(find.byType(SettingsPostsFragment)), listen: false);
      expect(prefs.get<bool>(switched), isFalse, reason: 'The switch should be stored');
      expect(prefs.get<bool>(other), isTrue, reason: 'The other filter should not change');
    });
  }

  testWidgets('Should not offer to apply the filters without any group', (tester) async {
    await _openFilters(tester);

    final row = tester.widget<ListTile>(find.widgetWithText(ListTile, 'Apply to all groups'));
    expect(row.enabled, isFalse, reason: 'There is no group to apply the filters to');
  });

  testWidgets('Should apply the filters to all groups only once confirmed', (tester) async {
    final id = (await tester.runAsync(() => createGroup('Tech', const [])))!;
    Future<bool> includesReplies() async => (await tester.runAsync(
      () async => (await readSubscriptionGroup(await Repository.readOnly(), id)).includeReplies,
    ))!;
    await _openFilters(tester);
    await tester.tap(find.text('Include replies'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply to all groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await includesReplies(), isTrue, reason: 'Cancelling should leave the groups as they are');

    await tester.tap(find.text('Apply to all groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await pumpUntil(
      tester,
      () => find.text('Filters applied to all groups').evaluate().isNotEmpty,
      reason: 'A message should tell that the filters were applied',
    );
    expect(await includesReplies(), isFalse, reason: 'The existing group should take the filters');
    await pumpUntilGone(tester, find.text('Apply to all groups'));
  });

  testWidgets('Should tell when the filters could not be applied', (tester) async {
    await tester.runAsync(() => createGroup('Tech', const []));
    await _openFilters(tester);
    await tester.runAsync(
      () async => (await Repository.writable()).execute('ALTER TABLE $tableSubscriptionGroup RENAME TO broken'),
    );

    await tester.tap(find.text('Apply to all groups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));

    await pumpUntil(
      tester,
      () => find.text('Something broke in QuaX.').evaluate().isNotEmpty,
      reason: 'A failure should not go unnoticed',
    );
    expect(find.text('Filters applied to all groups'), findsNothing, reason: 'Nothing was applied');
  });
}
