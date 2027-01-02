import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/account_status.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/settings/_account.dart';
import 'package:quax/settings/account_row.dart';
import 'package:quax/settings/accounts_model.dart';
import 'package:quax/user.dart';

import '../client/fresh_accounts.dart';
import '../ui/pump_app.dart';

Account _account(String screenName, {String? name}) =>
    Account(id: 'csrf-$screenName', authHeader: '{}', screenName: screenName, name: name);

class _UnreadableAccounts extends AccountsModel {
  @override
  Future<void> load() async => setError(StateError('The storage is locked'));
}

void main() {
  useFreshAccounts();
  setUp(AccountStatusTracker.forget);
  setUp(AccountsModel.forgetAskedProfiles);

  Future<void> pumpAccounts(WidgetTester tester, List<Account> accounts,
      {Future<Profile> Function(String screenName)? profileOf, Future<void> Function()? logIn}) async {
    // The webview of the login keeps its cookies on the Android side
    const cookies = MethodChannel('webview_cookie_manager');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(cookies, (_) async => true);
    for (final account in accounts) {
      await saveAccount(account);
    }
    final model = AccountsModel(profileOf: profileOf ?? (_) async => throw StateError('No profile is asked for'));
    await pumpInApp(
        tester,
        Navigator(
          onGenerateInitialRoutes: (_, _) =>
              [MaterialPageRoute(builder: (_) => SettingsAccountFragment(model: model, logIn: (_) async => await logIn?.call()))],
          onGenerateRoute: (settings) => MaterialPageRoute(settings: settings, builder: (_) => const SizedBox()),
        ));
  }

  void refuse(String screenName, AccountStatus status) =>
      AccountStatusTracker.recordRefusal(AccountEndpoint(account: 'csrf-$screenName', endpoint: '/Search'), status);

  testWidgets('Should show the name and screen name of each account', (tester) async {
    await pumpAccounts(tester, [_account('alice', name: 'Alice A.'), _account('bob', name: 'Bob B.')]);

    for (final text in ['Alice A.', '@alice', 'Bob B.', '@bob']) {
      expect(find.text(text), findsOneWidget, reason: '$text tells the accounts apart');
    }
    expect(find.text('Suspended by 𝕏'), findsNothing, reason: 'X refused no account');
  });

  testWidgets('Should offer to appeal for the suspended account only', (tester) async {
    refuse('alice', AccountStatus.suspended);
    await pumpAccounts(tester, [_account('alice', name: 'Alice'), _account('bob', name: 'Bob')]);

    expect(find.text('Suspended by 𝕏'), findsOneWidget, reason: 'Only one of the accounts is suspended');
    expect(
        find.descendant(
            of: find.widgetWithText(AccountRow, 'Alice'), matching: find.widgetWithText(FilledButton, 'Appeal')),
        findsOneWidget,
        reason: 'The appeal is one tap away, on the card of the suspended account');
  });

  testWidgets('Should offer to log in again when the session expired', (tester) async {
    refuse('alice', AccountStatus.sessionExpired);
    await pumpAccounts(tester, [_account('alice', name: 'Alice')]);

    expect(find.text('Session expired'), findsOneWidget, reason: 'The user should know why the account stopped working');
    expect(find.widgetWithText(FilledButton, 'Log in again'), findsOneWidget, reason: 'Logging in again fixes it');
  });

  testWidgets('Should show the actions of an account when it is tapped', (tester) async {
    await pumpAccounts(tester, [_account('alice', name: 'Alice')]);

    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();

    for (final action in ['View profile', 'Log in again', 'Remove from QuaX']) {
      expect(find.text(action), findsOneWidget, reason: '$action applies to any account');
    }
    expect(find.text('Appeal'), findsNothing, reason: 'The account is not suspended');
  });

  Future<void> askToRemove(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from QuaX'));
    await tester.pumpAndSettle();
  }

  testWidgets('Should remove only the chosen account, once confirmed', (tester) async {
    await pumpAccounts(tester, [_account('alice', name: 'Alice'), _account('bob', name: 'Bob')]);

    await askToRemove(tester, 'Alice');
    expect(find.textContaining('QuaX will no longer use @alice'), findsOneWidget,
        reason: 'Two accounts can have the same name, so the dialog says which one goes');
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect((await getAccounts()).map((a) => a.screenName), ['bob'], reason: 'The user deleted alice, not bob');
    expect(find.text('Alice'), findsNothing, reason: 'The page follows the deletion without being reopened');
  });

  testWidgets('Should keep the account when the removal is cancelled', (tester) async {
    await pumpAccounts(tester, [_account('alice', name: 'Alice')]);

    await askToRemove(tester, 'Alice');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(await getAccounts(), hasLength(1), reason: 'Logging in again takes time, so a slip must not delete it');
  });

  testWidgets('Should advise against adding the main account', (tester) async {
    await pumpAccounts(tester, [_account('alice', name: 'Alice')]);

    expect(find.text("Don't use your main account, 𝕏 may suspend the account you use"), findsOneWidget,
        reason: 'The user should know the risk before picking an account');
  });

  testWidgets('Should show an account as soon as its login is over', (tester) async {
    await pumpAccounts(tester, [_account('alice', name: 'Alice')],
        logIn: () => saveAccount(_account('bob', name: 'Bob')));

    await tester.tap(find.text('Add account'));
    await tester.pumpAndSettle();

    expect(find.text('Bob'), findsOneWidget, reason: 'The page is not to be closed and reopened to see it');
  });

  testWidgets('Should drop the expired session once logged in again', (tester) async {
    refuse('alice', AccountStatus.sessionExpired);
    await pumpAccounts(tester, [_account('alice', name: 'Alice')],
        logIn: () => saveAccount(Account(id: 'fresh', authHeader: '{}', screenName: 'alice', name: 'Alice')));

    await tester.tap(find.widgetWithText(FilledButton, 'Log in again'));
    await tester.pumpAndSettle();

    expect(find.text('Alice'), findsOneWidget, reason: 'The new session replaces the expired one');
    expect(find.text('Session expired'), findsNothing, reason: 'The new session works');
  });

  testWidgets('Should show a suspension found out while on another page', (tester) async {
    await pumpAccounts(tester, [_account('alice', name: 'Alice')]);
    final page = tester.state<NavigatorState>(find.byType(Navigator).last);

    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();
    refuse('alice', AccountStatus.suspended);
    await tester.tap(find.text('View profile'));
    await tester.pump();
    page.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();

    expect(find.text('Suspended by 𝕏'), findsOneWidget, reason: 'The accounts are the same, but not their status');
  });

  testWidgets('Should ask X once for the profile of an account saved without it', (tester) async {
    final asked = <String>[];
    await pumpAccounts(tester, [_account('alice'), _account('bob', name: 'Bob')], profileOf: (screenName) async {
      asked.add(screenName);
      return Profile(UserWithExtra()..name = 'Alice A.', []);
    });

    expect(find.text('Alice A.'), findsOneWidget, reason: 'The name shows as soon as X gave it');
    expect(asked, ['alice'], reason: 'The other account already has its name');
    expect((await getAccounts()).map((a) => a.name), unorderedEquals(['Alice A.', 'Bob']),
        reason: 'Saved, the name is not asked for again');
  });

  testWidgets('Should still show an account whose profile X refuses', (tester) async {
    await pumpAccounts(tester, [_account('alice')], profileOf: (_) async => throw StateError('refused'));

    expect(find.text('@alice'), findsOneWidget, reason: 'A suspended account must stay visible to be removed');
  });

  test('Should not ask again for a profile X refused', () async {
    var requests = 0;
    await saveAccount(_account('alice'));

    for (var opening = 0; opening < 3; opening++) {
      final model = AccountsModel(profileOf: (_) async {
        requests++;
        throw StateError('refused');
      });
      await model.load();
      await model.fetchMissingProfiles();
    }

    expect(requests, 1, reason: 'Too many requests get accounts suspended');
  });

  testWidgets('Should show an account whose name is empty', (tester) async {
    await pumpAccounts(tester, [_account('alice', name: '')]);

    expect(find.text('alice'), findsOneWidget, reason: 'An empty name tells nothing, and has no initial');
  });

  testWidgets('Should invite to add an account when there is none', (tester) async {
    await pumpAccounts(tester, []);

    expect(find.textContaining('needs at least one 𝕏 account'), findsOneWidget, reason: 'An empty page explains nothing');
  });

  testWidgets('Should offer to retry when the accounts cannot be read', (tester) async {
    await pumpInApp(tester, SettingsAccountFragment(model: _UnreadableAccounts(), logIn: (_) async {}));

    expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget,
        reason: 'An empty page would look like the accounts were lost');
    expect(find.text('Add account'), findsOneWidget, reason: 'A new login may be the only way out of the error');
  });

  testWidgets('Should leave room for the name next to a long button', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AccountStatusTracker.recordRefusal(
        AccountEndpoint(account: 'csrf-alice', endpoint: '/Search'), AccountStatus.sessionExpired);
    await pumpInApp(
      tester,
      MediaQuery.withClampedTextScaling(
        minScaleFactor: 1.5,
        child: AccountRow(account: _account('alice', name: 'Alice'), onAction: (_) {}, onShowActions: () {}),
      ),
      locale: const Locale('es'),
    );

    expect(tester.getSize(find.ancestor(of: find.text('Alice'), matching: find.byType(Expanded))).width, greaterThan(100),
        reason: 'The name tells which account to log in again');
  });
}
