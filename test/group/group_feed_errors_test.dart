import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/tweet/conversation.dart';

import '../fixture_client.dart';
import '../fixtures.dart';
import '../ui/fake_images.dart';
import 'open_feed.dart';

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());
  useFreshDatabase();

  testWidgets('Should show the tweets X sent to a feed along with an error, and the error above them', (tester) async {
    final recorded = fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true);

    await openFeed(
        tester, FixtureTwitterClient({'SearchTimeline': answering(recorded, withXError(recorded.body, internalXError))}));

    expect(find.byType(TweetConversation), findsWidgets, reason: 'The tweets X sent should still be listed');
    expect(find.text('𝕏 returned an error'), findsOneWidget, reason: 'What X reported wrong should not be hidden');
  });
}
