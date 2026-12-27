import 'dart:io';

import 'package:dart_twitter_api/twitter_api.dart' show Media, Size, Sizes;
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/_media.dart';

import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'pump_tweets.dart';

Media _media(String type) => createMediaFromUrl('https://x.test/a.jpg')
  ..type = type
  ..sizes = (Sizes()
    ..large = (Size()
      ..w = 400
      ..h = 300));

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  Future<(double counter, double middle)> pumpMedia(WidgetTester tester, String type) async {
    await pumpInApp(
      tester,
      withAppModels(TweetMedia(sensitive: false, media: [_media(type), _media('photo')], username: 'quax')),
      // Without the player, which the tests do not have
      prefs: {optionMediaDisableAutoload: true},
      settle: false,
    );
    return (tester.getCenter(find.text('1 / 2')).dx, tester.getCenter(find.byType(TweetMedia)).dx);
  }

  testWidgets('Should count the photos at the right', (tester) async {
    final (counter, middle) = await pumpMedia(tester, 'photo');

    expect(counter, greaterThan(middle), reason: 'Nothing else is at the right of a photo');
  });

  testWidgets('Should count a video away from its buttons', (tester) async {
    final (counter, middle) = await pumpMedia(tester, 'video');

    expect(counter, lessThan(middle), reason: 'At the right, the counter would hide the sound button and take its taps');
  });
}
