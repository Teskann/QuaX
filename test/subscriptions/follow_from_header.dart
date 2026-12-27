import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/subscriptions/subscription_kind.dart';
import 'package:quax/subscriptions/users_model.dart';

import '../pump_route.dart';
import 'fixtures.dart';

/// Follows what the page shows with the follow button of its [header], and waits for the button to offer to unfollow.
/// Also checks that the menu does not offer to hide it from the main feed. Gives the subscriptions then.
Future<List<Subscription>> followFromHeader(WidgetTester tester, Type header, SubscriptionKind kind) async {
  Finder inHeader(String label) => find.descendant(of: find.byType(header), matching: find.text(label));

  await tester.tap(inHeader('Subscribe'));
  await pumpUntilFound(tester, find.text('Add to groups'));
  await pumpTransition(tester);
  expect(find.text('Hide from main feed'), findsNothing,
      reason: 'The main feed shows accounts only, so a ${kind.name} has nothing to hide there');
  await tester.tap(find.text('Subscribe').last);
  await pumpUntilFound(tester, inHeader('Unsubscribe'));

  return tester.element(find.byType(header)).read<SubscriptionsModel>().state;
}
