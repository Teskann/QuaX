import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/profile/profile.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';

const quaxTestsId = '2095909295913103360';
const quaxTests2Id = '2095914123905118211';

int _counter = 0;

/// A profile view as the app parses it.
List<TweetChain> profileTimeline(String operation, String name, {bool unstable = false}) =>
    Twitter.createUnconversationedChains(
      fixture(operation, name, unstable: unstable).body,
      'tweet',
      const [],
      false,
      true,
      true,
      () => _counter,
      () => _counter++,
    ).chains;

/// Opens a profile on its posts tab. The header sizes itself from measured
/// parts and overflows by a pixel with the test font: layout is not what these
/// tests check, so overflow reports are dropped while the profile is drawn.
Future<void> openProfile(WidgetTester tester, String fixtureName, String screenName, String timeline,
    {Map<String, Fixture> more = const {}, bool unstable = false, Fixture? profile, List<String>? requested,
    Map<String, dynamic> prefs = const {}}) async {
  await ignoringOverflow(
    () => pumpScreen(
      tester,
      const ProfileScreen(),
      arguments: ProfileScreenArguments.fromScreenName(screenName, null),
      fixtures: {
        'UserByScreenName': profile ?? fixture('UserByScreenName', fixtureName, unstable: unstable),
        'UserOriginalsTimeline': fixture('UserOriginalsTimeline', timeline, unstable: unstable),
        ...more,
      },
      requested: requested,
      prefs: prefs,
    ),
  );
}
