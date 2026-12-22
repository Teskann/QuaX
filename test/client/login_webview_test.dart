import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/account_status.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/login_webview.dart';
import 'package:quax/ui/errors.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../fixtures.dart';
import '../ui/pump_app.dart';
import 'fresh_accounts.dart';

const _transactionFixtures = 'test/fixtures/XClientTransactionId';
const _session = {'ct0': 'abc', 'twid': 'u%3D42', 'auth_token': 'def'};

/// A WebView that shows nothing, and whose test says which page it reaches.
class _FakeWebViews extends WebViewPlatform {
  late UrlChangeCallback reach;

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) =>
      _FakeController(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) =>
      _FakeNavigation(params, this);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) => _FakeWidget(params);
}

class _FakeController extends PlatformWebViewController {
  _FakeController(super.params) : super.implementation();

  @override
  Future<void> loadRequest(LoadRequestParams params) async {}
  @override
  Future<void> clearLocalStorage() async {}
  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}
  @override
  Future<void> setUserAgent(String? userAgent) async {}
  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async {}
}

class _FakeNavigation extends PlatformNavigationDelegate {
  final _FakeWebViews views;

  _FakeNavigation(super.params, this.views) : super.implementation();

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {}
  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async => views.reach = onUrlChange;
}

class _FakeWidget extends PlatformWebViewWidget {
  _FakeWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// X, giving [answer] to the requests for a profile, and the files that sign them as recorded.
http.Client _xAnswering(FutureOr<(int, Map<String, dynamic>)> Function() answer) {
  final files = jsonDecode(File('$_transactionFixtures/sources.json').readAsStringSync()) as Map<String, dynamic>;
  return MockClient((sent) async {
    final file = files['${sent.url}'];
    if (file != null) return http.Response.bytes(File('$_transactionFixtures/$file').readAsBytesSync(), 200);
    final (status, body) = await answer();
    return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
  });
}

final _profile = fixture('UserByScreenName', 'quax-tests').body;

/// The files read before the test answer outside of its clock.
Future<void> _letXAnswer(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  await tester.pump();
}

void main() {
  useFreshAccounts();
  // The files that sign the requests are read once: the clock of a widget test would stop with them half read
  setUpAll(() => http.runWithClient(
      () => Twitter.getProfileByIdWithAuthHeader('42', const {}), () => _xAnswering(() => (200, _profile))));
  setUp(AccountStatusTracker.forget);

  const suspended = {
    'errors': [
      {'code': 64, 'message': 'Your account is suspended and is not permitted to access this feature.'},
    ],
  };

  /// Runs [test] on the login page, opened over a page that says "Accounts", with the [cookies] X left there. X answers
  /// [answer] to the request for the profile.
  Future<void> onLoginPage(WidgetTester tester, Future<void> Function(Future<void> Function() reachHome) test,
      {Map<String, String> cookies = _session, required FutureOr<(int, Map<String, dynamic>)> Function() answer}) async {
    final views = _FakeWebViews();
    WebViewPlatform.instance = views;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('webview_cookie_manager'),
        (call) async => call.method == 'getCookies'
            ? [for (final MapEntry(:key, :value) in cookies.entries) {'name': key, 'value': value}]
            : true);
    await http.runWithClient(() async {
      await pumpInApp(
          tester,
          Navigator(onGenerateInitialRoutes: (_, _) => [
                MaterialPageRoute(builder: (_) => const Text('Start')),
                MaterialPageRoute(builder: (_) => const Text('Accounts')),
                MaterialPageRoute(builder: (_) => const TwitterLoginWebview()),
              ]));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await test(() async {
        views.reach(const UrlChange(url: 'https://x.com/home'));
        await _letXAnswer(tester);
      });
    }, () => _xAnswering(answer));
  }

  testWidgets('Should save the account and offer to import its subscriptions', (tester) async {
    await onLoginPage(tester, answer: () => (200, _profile), (reachHome) async {
      await reachHome();
      await reachHome();
      await tester.pumpAndSettle();

      expect((await getAccounts()).map((a) => a.screenName), ['quax_tests'], reason: 'The user logged in');
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'The subscriptions are one tap away');
      expect(find.text('Accounts'), findsOneWidget, reason: 'X says twice that it is home, but one page closes');
    });
  });

  testWidgets('Should save a suspended account without offering an import', (tester) async {
    await onLoginPage(tester, answer: () => (403, suspended), (reachHome) async {
      await reachHome();
      await tester.pumpAndSettle();

      expect((await getAccounts()).single.userId, '42', reason: 'The user can then appeal with it');
      expect(find.text('Accounts'), findsOneWidget, reason: 'The page must not stay on the home page of X');
      expect(find.byType(AlertDialog), findsNothing, reason: 'Nothing can be imported without a name');
    });
  });

  testWidgets('Should offer to retry when X does not answer', (tester) async {
    var requests = 0;
    await onLoginPage(tester, answer: () => ++requests == 1 ? (503, <String, dynamic>{}) : (200, _profile), (reachHome) async {
      await reachHome();
      await tester.pumpAndSettle();
      expect(find.byType(AlertErrorWidget), findsOneWidget, reason: 'The user should know that the login failed');

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      await _letXAnswer(tester);
      await tester.pumpAndSettle();

      expect(await getAccounts(), hasLength(1), reason: 'X answered the second time');
    });
  });

  testWidgets('Should cancel the login when the user leaves meanwhile', (tester) async {
    final answered = Completer<(int, Map<String, dynamic>)>();
    await onLoginPage(tester, answer: () => answered.future, (reachHome) async {
      await reachHome();
      tester.state<NavigatorState>(find.byType(Navigator).last).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      answered.complete((200, _profile));
      await tester.pumpAndSettle();

      expect(await getAccounts(), isEmpty, reason: 'The page below would not show it');
      expect(find.text('Accounts'), findsOneWidget, reason: 'Only the login page closes');
    });
  });

  testWidgets('Should wait when X passes by its home page before the login', (tester) async {
    await onLoginPage(tester, cookies: {'ct0': 'abc'}, answer: () => (200, _profile), (reachHome) async {
      await reachHome();
      await tester.pumpAndSettle();

      expect(find.byType(AlertErrorWidget), findsNothing, reason: 'Nothing failed, the user has yet to log in');
      expect(await getAccounts(), isEmpty, reason: 'No one is logged in');
    });
  });
}
