import 'dart:io';

import 'package:dart_twitter_api/twitter_api.dart' show AbstractTwitterClient;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/group_screen.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/home/_feed.dart';
import 'package:quax/tweet/conversation.dart';

import '../fixture_client.dart';
import '../fixtures.dart';
import '../group/open_feed.dart';
import '../subscriptions/fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';

Future<void> _pump(
  WidgetTester tester,
  ShownFeedId shown,
  Widget body, {
  Map<String, dynamic> prefs = const {},
  List<Subscription>? followed,
  AbstractTwitterClient client = const FixtureTwitterClient({}),
}) {
  Twitter.client = client;
  return pumpInApp(
    tester,
    withAppModels(body, followed: followed ?? [account('dogs')]),
    settle: false,
    prefs: {optionMediaDisableAutoload: true, ...prefs},
    aboveApp: (app) => Provider.value(value: shown, child: app),
  );
}

/// Has no account to answer with until [loggedIn].
class _LoginClient extends FixtureTwitterClient {
  bool loggedIn = false;

  _LoginClient() : super({'HomeTimeline': fixture('HomeTimeline', 'vars-2a4d9c', unstable: true)});

  @override
  Future<Response> get(Uri uri, {Map<String, String>? headers, Duration? timeout}) =>
      loggedIn ? super.get(uri) : throw NoAccountAvailableException();
}

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());
  useFreshDatabase();

  testWidgets('Should open on For you when nobody is followed, and load it once the user logs in', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    forgetCachedAccounts();
    final x = _LoginClient();
    final shown = ShownFeedId()..showHomePage('feed');

    await _pump(tester, shown, FeedScreen(scrollController: FeedScrollController(), id: '-1', name: 'Feed'), followed: [], client: x);
    await settleFeed(tester);

    expect(find.text('For you'), findsWidgets, reason: 'Following would have nothing to show');
    expect(find.text('Add account'), findsOneWidget, reason: 'Nothing can load without an account');

    x.loggedIn = true;
    await tester.runAsync(() => saveAccount(Account(id: 'a1', authHeader: '{}', screenName: 'me')));
    await settleFeed(tester);

    expect(find.text('Add account'), findsNothing, reason: 'The account was just added');
    expect(find.byType(TweetConversation), findsWidgets, reason: 'The posts should load without any other action');
  });

  group('F22 the shown feed', () {
    testWidgets('Should be no feed when the home tab opens on For you', (tester) async {
      final shown = ShownFeedId()..showHomePage('feed');

      await _pump(
        tester,
        shown,
        FeedScreen(scrollController: FeedScrollController(), id: '-1', name: 'Feed'),
        prefs: {optionHomeDefaultFeedTab: FeedTab.foryou.name},
      );

      expect(shown.id, isNull, reason: 'For you, the default tab of the home feed, is not a feed the refresh loads');
    });

    testWidgets('Should be no feed once the main feed menu picks For you', (tester) async {
      final shown = ShownFeedId()..showHomePage('feed');
      await _pump(tester, shown, FeedScreen(scrollController: FeedScrollController(), id: '-1', name: 'Feed'));
      expect(shown.id, followingFeedId, reason: 'The home feed opens on Following by default');

      // The feed keeps a spinner turning, so the menu gets a fixed time to open
      await tester.tap(find.byType(DropdownMenu<FeedTab>));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('For you').last);
      await tester.pump(const Duration(seconds: 1));

      expect(shown.id, isNull, reason: 'For you, picked in the menu, is not a feed the refresh loads');
    });

    testWidgets('Should show the group opened in place of one closing', (tester) async {
      final shown = ShownFeedId()..showHomePage('trending');
      final navigator = GlobalKey<NavigatorState>();
      Route<void> groupRoute(String id) => MaterialPageRoute(
        settings: RouteSettings(
          arguments: GroupScreenArguments(id: id, name: id),
        ),
        builder: (_) => const GroupScreen(),
      );

      await _pump(tester, shown, Navigator(key: navigator, onGenerateRoute: (_) => groupRoute('7')));
      await settleFeed(tester);
      expect(shown.id, '7', reason: 'The group opened over the tabs is on screen');

      navigator.currentState!.pushReplacement(groupRoute('8'));
      await settleFeed(tester);
      await tester.pumpAndSettle();

      expect(shown.id, '8', reason: 'The group that closed after the other one opened must not hide it');
    });
  });
}
