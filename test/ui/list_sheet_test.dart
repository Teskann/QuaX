import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/list_sheet.dart';

import 'pump_app.dart';

void main() {
  testWidgets('Should open a long list of choices on the current one', (tester) async {
    await pumpInApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showListSheet<int>(
            context,
            (_) => ListSheetChoices(
              title: 'Numbers',
              choices: {for (var i = 0; i < 40; i++) i: 'Number $i'},
              selected: 30,
            ),
          ),
          child: const Text('Open'),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Number 30').hitTestable(), findsOneWidget, reason: 'The user should see what is chosen now');
  });
}
