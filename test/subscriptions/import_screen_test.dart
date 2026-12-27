import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/subscriptions/_import.dart';
import 'package:quax/subscriptions/subscriptions.dart' show openImport;

import '../client/fresh_accounts.dart';
import '../group/open_feed.dart';
import '../tweet/pump_tweets.dart';
import '../ui/pump_app.dart';
import 'fixtures.dart';
import 'followed_accounts_client.dart';

void main() {
  useFreshDatabase();
  useFreshAccounts();

  /// Opens the import from a page of its own, to tell where the user ends up after it.
  Future<void> openFromHome(WidgetTester tester) async {
    await pumpInApp(
      tester,
      Builder(builder: (context) => TextButton(onPressed: () => openImport(context), child: const Text('Home'))),
      aboveApp: withAppModels,
    );
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
  }

  Future<void> finishImport(WidgetTester tester) => pumpUntil(
    tester,
    () => find.byIcon(Icons.check_circle).evaluate().isNotEmpty,
    reason: 'The import should finish',
  );

  Finder button(String label) => find.widgetWithText(FilledButton, label);

  testWidgets('Should only offer another account when none is logged in', (tester) async {
    await openFromHome(tester);

    expect(button('Import'), findsNothing, reason: 'There is no account to import from yet');
    expect(find.text('Import from another account'), findsOneWidget, reason: 'Any public account can be imported');
  });

  testWidgets('Should import a logged in account in one tap, reading its profile once', (tester) async {
    final x = FollowedAccountsClient(pageCount: 3);
    Twitter.client = x;
    await saveAccount(Account(id: 'csrf', screenName: 'quax_tests', authHeader: '{}'));
    await openFromHome(tester);

    await tester.tap(button('Import'));
    await finishImport(tester);

    expect(x.pageRequests.length, 3, reason: 'Every page should be asked once');
    expect(x.profileRequests, 1, reason: 'The pages should reuse the profile read to size the import');

    await tester.tap(button('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget, reason: 'Finishing should close the import');
  });

  testWidgets('Should import another account once its username is typed', (tester) async {
    Twitter.client = FollowedAccountsClient(pageCount: 1);
    await openFromHome(tester);
    await tester.tap(find.text('Import from another account'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(button('Import')).onPressed,
      isNull,
      reason: 'There is no username to import from yet',
    );

    await tester.enterText(find.byType(TextFormField), 'someone');
    await tester.pump();
    await tester.tap(button('Import'));
    await finishImport(tester);

    await tester.tap(button('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget, reason: 'Finishing should close the choice of the account too');
    expect(find.byType(SubscriptionImportScreen), findsNothing, reason: 'No page of the import should be left');
  });

  testWidgets('Should start at once for the account that just logged in', (tester) async {
    Twitter.client = FollowedAccountsClient(pageCount: 1);
    await pumpInApp(
      tester,
      const SubscriptionImportScreen(screenName: 'quax_tests'),
      aboveApp: withAppModels,
      settle: false,
    );
    await finishImport(tester);

    expect(button('Finish'), findsOneWidget, reason: 'The user already said which account to import');
  });
}
