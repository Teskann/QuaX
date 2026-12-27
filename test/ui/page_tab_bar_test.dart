import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/page_tab_bar.dart';

import 'pump_app.dart';

const _width = 400.0;

Future<void> _pumpTabs(WidgetTester tester, List<String> names, {double textScale = 1}) => pumpInApp(
  tester,
  MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: _width,
        child: DefaultTabController(
          length: names.length,
          child: FullWidthTabBar(names: names),
        ),
      ),
    ),
  ),
);

double _scrollable(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent;

void main() {
  for (final textScale in [1.0, 1.5]) {
    testWidgets('Should fill the width when the names fit, with a text $textScale times as large', (tester) async {
      await _pumpTabs(tester, ['One', 'Three'], textScale: textScale);

      final left = tester.getTopLeft(find.text('One')).dx;
      final right = _width - tester.getTopRight(find.text('Three')).dx;
      expect(left, greaterThan(50), reason: 'The free space should be shared between the tabs');
      expect(right, moreOrLessEquals(left, epsilon: 1), reason: 'Both sides should get the same space');
      expect(_scrollable(tester), lessThan(1), reason: 'Tabs that fit should not scroll');
    });
  }

  testWidgets('Should scroll when the names do not fit', (tester) async {
    final names = [for (var i = 0; i < 6; i++) 'Long name $i'];
    await _pumpTabs(tester, names);

    expect(_scrollable(tester), greaterThan(0), reason: 'Every tab should stay reachable');
    expect(
      tester.getTopLeft(find.text(names[1])).dx - tester.getTopRight(find.text(names[0])).dx,
      moreOrLessEquals(24, epsilon: 1),
      reason: 'The names should keep their usual gap',
    );
  });
}
