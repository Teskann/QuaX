import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/_feed.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/ui/errors.dart';

import '../ui/pump_app.dart';

void main() {
  testWidgets('Should invite to add an account when there is none', (tester) async {
    await pumpInApp(tester, EmptyGroupFeed(groupId: 'g1', accounts: () async => []));

    expect(find.text('No account available right now'), findsOneWidget,
        reason: 'Without an account the feed cannot load, which matters more than having no subscriptions');
    expect(find.text('Add account'), findsOneWidget, reason: 'The user should be able to log in from the feed');
    expect(find.text('This group contains no subscriptions!'), findsNothing,
        reason: 'Subscribing would not help without an account');
  });

  testWidgets('Should say the group is empty when an account is there', (tester) async {
    await pumpInApp(
        tester, EmptyGroupFeed(groupId: 'g1', accounts: () async => [Account(id: 'a1', authHeader: '{}', screenName: 'me')]));

    expect(find.text('This group contains no subscriptions!'), findsOneWidget,
        reason: 'With an account, subscribing is all the feed needs');
    expect(find.text('Add account'), findsNothing, reason: 'There is no account problem to report');
  });

  testWidgets('Should show the card right below the bar of the feed', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 150);
    addTearDown(tester.view.reset);
    await pumpInApp(tester, EmptyGroupFeed(groupId: 'g1', accounts: () async => []));

    expect(tester.getTopLeft(find.byType(ErrorCard)).dy, 0,
        reason: 'The bar above already leaves room for the status bar');
  });

  testWidgets('Should invite to follow someone when Following is empty', (tester) async {
    await pumpInApp(
      tester,
      EmptyGroupFeed(
        groupId: followingFeedId,
        accounts: () async => [Account(id: 'a1', authHeader: '{}', screenName: 'me')],
      ),
    );

    expect(find.text('No subscriptions. Try searching or importing some!'), findsOneWidget,
        reason: 'Following is not a group, and the user should know what to do');
  });

  testWidgets('Should stop inviting to add an account once the user logged in', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    forgetCachedAccounts();
    await pumpInApp(tester, const EmptyGroupFeed(groupId: 'g1'));
    expect(find.text('Add account'), findsOneWidget, reason: 'There is no account yet');

    await saveAccount(Account(id: 'a1', authHeader: '{}', screenName: 'me'));
    await tester.pumpAndSettle();

    expect(find.text('Add account'), findsNothing, reason: 'The account was just added');
  });
}
