import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/group_screen.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/home/_feed.dart';

import '../fixture_client.dart';
import '../group/open_feed.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';

Future<void> _pump(WidgetTester tester, ShownFeedId shown, Widget body, {Map<String, dynamic> prefs = const {}}) {
  Twitter.client = FixtureTwitterClient({});
  return pumpInApp(
    tester,
    withAppModels(body),
    settle: false,
    prefs: {optionMediaDisableAutoload: true, ...prefs},
    aboveApp: (app) => Provider.value(value: shown, child: app),
  );
}

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());
  useFreshDatabase();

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
