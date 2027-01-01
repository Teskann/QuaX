import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/home/home_screen.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/ui/back_interceptors.dart';

import '../ui/pump_app.dart';

final _backInterceptors = BackInterceptors();
var _shownFeedId = ShownFeedId();

Future<Map<int, FocusNode>> pumpNavigation(WidgetTester tester, List<NavigationPage> pages,
    {Widget Function(NavigationPage page)? pageOf}) async {
  var focusNodes = <int, FocusNode>{};
  await pumpInApp(
    tester,
    Builder(
      builder: (context) => ScaffoldWithBottomNavigation(
        pages: pages,
        prefs: PrefService.of(context, listen: false),
        initialPage: 0,
        builder: (scrollControllers, nodes) {
          focusNodes = Map.of(nodes);
          return pages.map(pageOf ?? (page) => Text(page.id)).toList();
        },
      ),
    ),
    prefs: {optionShowNavigationLabels: true},
    aboveApp: (app) => MultiProvider(
      providers: [Provider.value(value: _backInterceptors), Provider.value(value: _shownFeedId)],
      child: app,
    ),
  );
  return focusNodes;
}

void main() {
  final [feed, subscriptions, search, _] = defaultHomePages;
  final groupTab = NavigationPage('group-42', (_) => 'Group', const Icon(Icons.group), const Icon(Icons.group));

  setUp(() => _shownFeedId = ShownFeedId());

  testWidgets('Should give a focus node to a home tab enabled after the start', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions]);
    final focusNodes = await pumpNavigation(tester, [feed, subscriptions, search]);

    expect(focusNodes.keys, [0, 1, 2],
        reason: 'The Search tab reads its focus node by index, so a tab added later needs one too');
  });

  testWidgets('Should select a home tab enabled after the start when it is tapped', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions]);
    await pumpNavigation(tester, [feed, subscriptions, search]);

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 2,
        reason: 'The tab shown and the tab highlighted should be the Search tab that was tapped');
  });

  testWidgets('Should drop the focus node of a home tab that was disabled', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions, search]);
    final focusNodes = await pumpNavigation(tester, [feed, subscriptions]);

    expect(focusNodes.keys, [0, 1], reason: 'A removed tab should not keep a focus node');
  });

  testWidgets('Should give the back button to the tab on screen', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions]);
    expect(_backInterceptors.shownPage, feed.id, reason: 'The first tab shows at start');

    await tester.tap(find.text('Subscriptions'));
    await tester.pumpAndSettle();

    expect(_backInterceptors.shownPage, subscriptions.id,
        reason: 'A search left open in the subscriptions tab should close on back once that tab shows');
  });

  testWidgets('Should give the back button to the tab that takes the place of the one on screen', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions]);
    await pumpNavigation(tester, [subscriptions, feed]);

    expect(_backInterceptors.shownPage, subscriptions.id,
        reason: 'Back would close the app rather than the search of the tab on screen');
  });

  testWidgets('Should close the keyboard when another tab opens', (tester) async {
    await pumpNavigation(tester, [feed, subscriptions], pageOf: (page) => TextField(key: Key(page.id)));
    await tester.tap(find.byKey(Key(feed.id)));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue, reason: 'A tap on a field should open the keyboard');

    await tester.tap(find.text('Subscriptions'));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse, reason: 'The field is no longer on screen');
  });

  group('F22 the shown feed', () {
    testWidgets('Should follow the tab the user swipes to', (tester) async {
      await pumpNavigation(tester, [feed, groupTab]);
      expect(_shownFeedId.id, followingFeedId, reason: 'The first tab shows the main feed at start');

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();

      expect(_shownFeedId.id, '42', reason: 'Swiping to the group tab shows its feed');
    });

    testWidgets('Should follow the tab on screen when the tabs change', (tester) async {
      await pumpNavigation(tester, [feed, subscriptions]);
      await pumpNavigation(tester, [groupTab, subscriptions]);

      expect(_shownFeedId.id, '42', reason: 'The tab on screen became the group tab');
    });

    testWidgets('Should not change when a screen opens over the tabs', (tester) async {
      await pumpNavigation(tester, [feed, subscriptions]);

      Navigator.of(tester.element(find.text('feed'))).push(MaterialPageRoute(builder: (_) => const Text('Profile')));
      await tester.pumpAndSettle();

      expect(_shownFeedId.id, followingFeedId, reason: 'A profile opened over the feed leaves the feed shown');
    });
  });
}
