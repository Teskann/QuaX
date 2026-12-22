import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/subscriptions/_import.dart';

import '../client/fresh_accounts.dart';
import '../group/open_feed.dart';
import '../tweet/pump_tweets.dart';
import '../ui/pump_app.dart';
import 'fixtures.dart';
import 'followed_accounts_client.dart';

void main() {
  useFreshDatabase();
  useFreshAccounts();

  FilledButton importButton(WidgetTester tester) => tester.widget<FilledButton>(find.byType(FilledButton));

  testWidgets('Should only offer to import once a username is typed', (tester) async {
    await pumpInApp(tester, const SubscriptionImportScreen());

    expect(importButton(tester).onPressed, isNull, reason: 'There is no account to import from yet');

    await tester.enterText(find.byType(TextFormField), 'someone');
    await tester.pump();

    expect(importButton(tester).onPressed, isNotNull, reason: 'A username is all the import needs');
  });

  testWidgets('Should be ready to import the account it was opened for', (tester) async {
    await pumpInApp(tester, const SubscriptionImportScreen(screenName: 'me'));

    expect(find.text('me'), findsOneWidget, reason: 'The username should be filled in already');
    expect(importButton(tester).onPressed, isNotNull, reason: 'Nothing is left to type before importing');
  });

  testWidgets('Should read the profile once when importing several pages', (tester) async {
    final x = FollowedAccountsClient(pageCount: 3);
    Twitter.client = x;
    await pumpInApp(tester, withAppModels(const SubscriptionImportScreen(screenName: 'quax_tests')));

    await tester.tap(find.byType(FilledButton));
    await pumpUntil(tester, () => find.byIcon(Icons.check_circle).evaluate().isNotEmpty,
        reason: 'The import should finish');

    expect(x.pageRequests.length, 3, reason: 'Every page should be asked once');
    expect(x.profileRequests, 1, reason: 'The pages should reuse the profile read to size the import');
  });
}
