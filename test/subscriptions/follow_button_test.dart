import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/user.dart';

import '../group/open_feed.dart';
import '../ui/pump_app.dart';
import 'fixtures.dart';

void main() {
  useFreshDatabase();

  testWidgets('Should leave most of the width to the name beside a long label', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dogs = account('dogs');
    await tester.runAsync(() => follow([dogs]));

    await pumpInApp(
      tester,
      UserTile(user: dogs),
      locale: const Locale('es'),
      prefs: subscriptionPrefDefaults,
      aboveApp: withSubscriptionModels(),
      settle: false,
    );
    await pumpUntilFound(tester, find.text('Cancelar la suscripción'));

    expect(tester.takeException(), isNull, reason: 'The button should fit in the row');
    expect(tester.getSize(find.byType(FollowButton)).width, lessThanOrEqualTo(360 * 0.4),
        reason: 'The label should be cut rather than hide the name of the account');
  });
}
