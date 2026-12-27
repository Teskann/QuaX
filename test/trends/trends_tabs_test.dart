import 'dart:convert';

import 'package:dart_twitter_api/twitter_api.dart' show TrendLocation;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/trends/_tabs.dart';
import 'package:quax/trends/trends_model.dart';

import '../ui/pump_app.dart';

/// Counts who still observes the locations.
class _ObservedLocations extends UserTrendLocationModel {
  int observers = 0;

  _ObservedLocations(super.prefs);

  @override
  Disposer observer({
    void Function(UserTrendLocations state)? onState,
    void Function(bool loading)? onLoading,
    void Function(dynamic error)? onError,
  }) {
    observers++;
    final stop = super.observer(onState: onState, onLoading: onLoading, onError: onError);
    return () {
      observers--;
      return stop();
    };
  }
}

void main() {
  late _ObservedLocations locations;

  setUp(() {
    final worldwide = {'name': 'Worldwide', 'woeid': 1};
    locations = _ObservedLocations(
      PrefServiceCache(
        defaults: {
          optionUserTrendsLocations: jsonEncode({
            'active': worldwide,
            'locations': [worldwide],
          }),
        },
      ),
    );
  });

  Future<void> pumpTabs(WidgetTester tester) => pumpInApp(
    tester,
    const TrendsTabBar(),
    aboveApp: (app) => Provider<UserTrendLocationModel>.value(value: locations, child: app),
  );

  testWidgets('Should release the controller of the tabs it replaces when a location is added', (tester) async {
    await pumpTabs(tester);
    final replaced = tester.widget<TabBar>(find.byType(TabBar)).controller!;

    locations.set(TrendLocation.fromJson({'name': 'France', 'woeid': 23424819}));
    await tester.pumpAndSettle();

    expect(find.text('France'), findsOneWidget, reason: 'The location just added should have its tab');
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller!.index, 1, reason: 'It should be the one selected');
    expect(replaced.animation, isNull, reason: 'A controller left behind would keep its ticker for as long as the page');
  });

  testWidgets('Should stop following the locations once the page closes', (tester) async {
    await pumpTabs(tester);

    await pumpInApp(tester, const SizedBox());

    expect(locations.observers, 0, reason: 'The model lives as long as the app, and would keep each closed page');
  });
}
