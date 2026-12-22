import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/home/home_model.dart';
import 'package:quax/settings/_account.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/ui/errors.dart';

import '../client/fresh_accounts.dart';
import 'pump_app.dart';

Future<void> pumpCard(WidgetTester tester, Object error) =>
    pumpInApp(tester, ErrorCard(error: error, stackTrace: null, prefix: (_) => 'Unable to load', onRetry: () {}));

AccountSuspendedException suspensionOf(String? screenName) => AccountSuspendedException(
    screenName, HttpException(Response('{"errors":[{"code":64,"message":"Your account is suspended."}]}', 403)));

/// Records the text copied and the links opened in the browser.
({List<String> copied, List<String> opened}) recordAppeals(WidgetTester tester) {
  final appeals = (copied: <String>[], opened: <String>[]);
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') appeals.copied.add((call.arguments as Map)['text'] as String);
    return null;
  });
  messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/url_launcher'), (call) async {
    appeals.opened.add((call.arguments as Map)['url'] as String);
    return true;
  });
  return appeals;
}

void main() {
  useFreshAccounts();

  testWidgets('Should offer to report an unexpected error, and to retry', (tester) async {
    await pumpCard(tester, StateError('boom'));

    expect(find.text('Unable to load'), findsOneWidget, reason: 'The title should say what failed');
    expect(find.text('Bad state: boom'), findsOneWidget, reason: 'The technical reason should be shown below');
    expect(find.widgetWithText(FilledButton, 'Report'), findsOneWidget,
        reason: 'An unexpected error is a bug, so reporting it is the primary action');
    expect(find.widgetWithText(TextButton, 'Retry'), findsOneWidget, reason: 'Retrying should stay available');
  });

  testWidgets('Should offer to add an account rather than to report a rate limit', (tester) async {
    await pumpCard(tester, RateLimitedException());

    expect(find.widgetWithText(FilledButton, 'Add account'), findsOneWidget,
        reason: 'Another account is what gets the user past a rate limit');
    expect(find.text('Report'), findsNothing, reason: 'A rate limit is not a bug, reports would only be noise');
    expect(find.text('Unable to load'), findsNothing,
        reason: 'The rate limit title explains the problem better than the generic message');
  });

  testWidgets('Should tell how much of a feed could load when some of its searches were rate limited', (tester) async {
    await pumpCard(tester, FeedRateLimitedException(DateTime.now(), loaded: 128, total: 300));

    expect(find.text('The whole feed could not be loaded'), findsOneWidget,
        reason: 'Part of the feed is shown, so the title should say it is incomplete rather than only rate limited');
    expect(find.textContaining('Try again at '), findsOneWidget,
        reason: 'X said when the quota comes back, so the user should know when to retry');
    expect(find.textContaining('Subscriptions loaded: 128/300'), findsOneWidget,
        reason: 'The user should see how much of the feed is missing, which hints at too many subscriptions');
    expect(find.widgetWithText(FilledButton, 'Add account'), findsOneWidget,
        reason: 'Another account raises the quota, which is what gets the whole feed loaded');
  });

  testWidgets('Should name the account X logged out and offer to log in again', (tester) async {
    await pumpCard(tester, SessionRejectedException('alice'));

    expect(find.text('𝕏 logged out @alice'), findsOneWidget, reason: 'The user should know which account to log in');
    expect(find.widgetWithText(FilledButton, 'Log in again'), findsOneWidget,
        reason: 'Logging in again replaces the session X ended, which is the only fix');
    expect(find.text('Report'), findsNothing, reason: 'A session ended by X is not a bug of QuaX');
  });

  testWidgets('Should only offer to retry when X answers 404', (tester) async {
    await pumpCard(tester, NotFoundException());

    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget,
        reason: 'A 404 happens now and then in normal use and retrying is the only useful action, '
            'so it is the main one');
    expect(find.widgetWithText(TextButton, 'Retry'), findsNothing, reason: 'Retry should not be offered twice');
    expect(find.text('Add account'), findsNothing, reason: 'A 404 does not mean the accounts are broken');
    expect(find.text('Report'), findsNothing, reason: 'A 404 is expected from X, not a bug of the app');
  });

  testWidgets('Should show what X answered and offer to report it when X returns an error', (tester) async {
    await pumpCard(tester, XApiError('Dependency: Internal error'));

    expect(find.text('𝕏 returned an error'), findsOneWidget, reason: 'The title should say the error comes from X');
    expect(find.text('Dependency: Internal error'), findsOneWidget,
        reason: 'The message of X should be shown, it is what a bug report needs');
    expect(find.widgetWithText(FilledButton, 'Report'), findsOneWidget,
        reason: 'X may answer an error because QuaX sent a wrong request, so it should be reported');
  });

  testWidgets('Should show the message of X rather than the whole answer to a refused request', (tester) async {
    await pumpCard(
        tester, HttpException(Response('{"errors":[{"code":200,"message":"Forbidden for this account."}]}', 403)));

    expect(find.text('Forbidden for this account.'), findsOneWidget, reason: 'X says what is wrong in plain words');
    expect(find.textContaining('statusCode'), findsNothing, reason: 'The raw answer means nothing to the user');
    expect(find.widgetWithText(FilledButton, 'Report'), findsOneWidget, reason: 'The refusal can come from QuaX');
  });

  testWidgets('Should show the raw answer when X gives no message', (tester) async {
    await pumpCard(tester, HttpException(Response('<html>Over capacity</html>', 503)));

    expect(find.textContaining('statusCode: 503'), findsOneWidget, reason: 'Nothing else tells what happened');
  });

  testWidgets('Should name the account X suspended, and offer to report it, to open the accounts and to appeal',
      (tester) async {
    await pumpCard(tester, suspensionOf('alice'));

    expect(find.text('𝕏 suspended your account (@alice)'), findsOneWidget,
        reason: 'The user should know at once which account');
    expect(find.widgetWithText(FilledButton, 'Appeal'), findsOneWidget, reason: 'It is the only way back');
    expect(find.widgetWithText(TextButton, 'Report'), findsOneWidget,
        reason: 'Suspensions are known already, but numbers help to find what causes them');
    expect(find.widgetWithText(TextButton, 'Accounts'), findsOneWidget, reason: 'The user can drop the account');
    expect(find.text('Retry'), findsNothing, reason: 'X refuses every search of a suspended account');
  });

  testWidgets('Should say that X suspended the account when its name is unknown', (tester) async {
    await pumpCard(tester, suspensionOf(null));

    expect(find.text('𝕏 suspended your account'), findsOneWidget, reason: 'The title needs no name');
  });

  testWidgets('Should copy a message and open the form in the browser to appeal for an unknown account',
      (tester) async {
    final appeals = recordAppeals(tester);
    await pumpCard(tester, suspensionOf(null));

    await tester.tap(find.widgetWithText(FilledButton, 'Appeal'));
    await tester.pumpAndSettle();

    expect(appeals.copied.single, contains('my account'), reason: 'The user pastes it in the form');
    expect(find.text('Appeal message copied, paste it in the form'), findsOneWidget,
        reason: 'The user should know what the message copied is for');
    expect(appeals.opened, [suspensionAppealUrl], reason: 'Without the session of the account, the user logs in there');
  });

  testWidgets('Should appeal for the account named, in the browser when it is no longer saved', (tester) async {
    final appeals = recordAppeals(tester);
    await pumpCard(tester, suspensionOf('alice'));

    await tester.tap(find.text('Appeal'));
    await tester.pumpAndSettle();

    expect(appeals.copied.single, contains('@alice'), reason: 'X should know which account the appeal is for');
    expect(appeals.opened, [suspensionAppealUrl], reason: 'No session is left to open the form with');
  });

  testWidgets('Should copy statistics without any name and open the issue about suspensions', (tester) async {
    final reports = recordAppeals(tester);
    final toasts = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('browser_resolver'), (call) async {
      if (call.method == 'showToast') toasts.add(call.arguments as String);
      return null;
    });
    PackageInfo.setMockInitialValues(
        appName: 'QuaX', packageName: 'quax', version: '4.24.5', buildNumber: '1', buildSignature: '');
    final groups = GroupsModel()
      ..update([
        SubscriptionGroup(
            id: 'g1', name: 'Secret', icon: 'rss', color: null, numberOfMembers: 12, createdAt: DateTime(2026)),
      ]);
    final home = HomeModel(
        PrefServiceCache(defaults: {
          optionHomePages: ['feed', 'group-deleted', 'group-g1']
        }),
        groups);
    await tester.runAsync(home.loadPages);
    await pumpInApp(tester, ErrorCard(error: suspensionOf('alice'), stackTrace: null, prefix: (_) => 'Unable to load'),
        aboveApp: (app) => MultiProvider(providers: [
              Provider.value(value: groups),
              Provider.value(value: home),
              Provider(create: (_) => SubscriptionsModel(PrefServiceCache(), groups)),
            ], child: app));

    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();

    expect(reports.copied.single, contains('Group 1: 12 subscriptions, on home tab 2'),
        reason: 'The user pastes the statistics in the issue, where a deleted group must not shift the tabs');
    expect(reports.copied.single, isNot(anyOf(contains('alice'), contains('Secret'))), reason: 'The issue is public');
    expect(toasts, ['Statistics copied, paste them if you want to share them'],
        reason: 'The user should know what was copied, and that nothing was sent');
    expect(reports.opened, [suspensionIssueUrl], reason: 'One issue gathers the suspensions, rather than one each');
  });

  testWidgets('Should open the accounts from the card of a suspension', (tester) async {
    await pumpCard(tester, suspensionOf('alice'));

    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsAccountFragment), findsOneWidget, reason: 'The suspended account is deleted there');
  });

  testWidgets('Should explain a search X refused, without offering to report it', (tester) async {
    await pumpCard(tester, RejectedSearchException(XApiError('InvalidArgument: BadRequest', kind: 'Validation')));

    expect(find.text('𝕏 rejected this search'), findsOneWidget, reason: 'The title should say X refused the search');
    expect(find.text("𝕏 doesn't accept some combinations of words and filters. Try again with another search."),
        findsOneWidget, reason: 'The user should know the search itself has to change');
    expect(find.text('InvalidArgument: BadRequest'), findsNothing,
        reason: 'The technical message of X means nothing to the user who typed the search');
    expect(find.text('Report'), findsNothing, reason: 'The search typed is at fault, not QuaX');
  });

  testWidgets('Should tell when a rate limit ends, if X told us', (tester) async {
    await pumpCard(tester, RateLimitedException(DateTime.now().add(const Duration(minutes: 10))));

    expect(find.textContaining('Rate limited by 𝕏 until'), findsOneWidget,
        reason: 'The title should tell when the quota comes back, so the user can decide between waiting and '
            'adding an account');
  });

  testWidgets('Should not tell when a rate limit ends, if X did not say', (tester) async {
    await pumpCard(tester, RateLimitedException());

    expect(find.text('Rate limited by 𝕏'), findsOneWidget,
        reason: 'Without a reset time from X there is nothing reliable to show, so the plain title should stay');
  });

  testWidgets('Should look like a tweet, with a bright red icon', (tester) async {
    await pumpCard(tester, StateError('boom'));

    final context = tester.element(find.byType(ErrorCard));
    final colors = Theme.of(context).colorScheme;
    final red = Colors.red.harmonizeWith(colors.primary);
    expect(tester.widget<Icon>(find.byIcon(Icons.error_outline)).color, red,
        reason: 'The icon should use a red brighter than the error color of the theme');
    expect(tester.widget<Card>(find.byType(Card)).color, tweetCardColor(context),
        reason: 'The card sits among tweets, so it should share their background, true black mode included');
  });

  testWidgets('Should unfold long details when tapped, and fold them back on a second tap', (tester) async {
    final details = List.filled(15, 'Something went really wrong.').join(' ');
    await pumpCard(tester, StateError(details));

    Text detailsText() => tester.widget<Text>(find.textContaining('Something went'));
    expect(detailsText().maxLines, 2, reason: 'Long details should first be clamped to keep the card compact');

    await tester.tap(find.textContaining('Something went'));
    await tester.pumpAndSettle();
    expect(detailsText().maxLines, isNull, reason: 'Tapping the details should reveal them entirely');

    await tester.tap(find.textContaining('Something went'));
    await tester.pumpAndSettle();
    expect(detailsText().maxLines, 2, reason: 'Tapping again should fold the details back');
  });

  testWidgets('Should not offer to unfold details that already fit', (tester) async {
    await pumpCard(tester, StateError('boom'));

    expect(find.ancestor(of: find.text('Bad state: boom'), matching: find.byType(GestureDetector)), findsNothing,
        reason: 'Short details should not react to taps');
  });

  testWidgets('Should keep buttons smaller than the title, with as much space below them as above the title',
      (tester) async {
    await pumpInApp(
        tester,
        SingleChildScrollView(
            child: ErrorCard(
                error: StateError('boom'), stackTrace: null, prefix: (_) => 'Unable to load', onRetry: () {})));

    double fontSize(Finder finder) => tester.renderObject<RenderParagraph>(finder).text.style!.fontSize!;
    final title = fontSize(find.text('Unable to load'));
    expect(fontSize(find.text('Report')), lessThan(title), reason: 'The primary button should not outweigh the title');
    expect(fontSize(find.text('Retry')), lessThan(title), reason: 'The retry button should not outweigh the title');

    final card = tester.getRect(find.byType(Card));
    final top = tester.getRect(find.byIcon(Icons.error_outline)).top - card.top;
    final bottom = card.bottom - tester.getRect(find.byType(FilledButton)).bottom;
    expect(bottom, top, reason: 'The space under the buttons should match the one above the title');
  });
}
