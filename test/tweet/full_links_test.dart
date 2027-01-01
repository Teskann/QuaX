import 'dart:io';

import 'package:dart_twitter_api/twitter_api.dart' show Url, UserEntityUrl;
import 'package:flutter_test/flutter_test.dart';
import 'package:pref/pref.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/profile/_profile_metadata.dart';
import 'package:quax/tweet/tweet.dart';

import '../fixtures.dart';
import '../profile/pump_profile.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'pump_tweets.dart';

const _postWithLink = '2095921351106146703';
const _cutOffLink = 'serverpod.dev/blog/flutter-3…';
const _fullLink = 'serverpod.dev/blog/flutter-3d-game';

Url _makeLong(Url link) => link
  ..displayUrl = _cutOffLink
  ..expandedUrl = 'https://$_fullLink';

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('Should show the links of a post in full as soon as the setting is on', (tester) async {
    final chains = Twitter.parseTweetDetail(fixture('TweetDetail', _postWithLink).body).chains;
    _makeLong(tweetsOf(chains).firstWhere((tweet) => tweet.idStr == _postWithLink).entities!.urls!.single);
    await pumpChains(tester, chains);
    expect(links(_postWithLink), contains(_cutOffLink),
        reason: 'The setting is off by default, so the link should be cut off as on X');

    PrefService.of(tester.element(find.byType(TweetTile).first), listen: false).set(optionShowFullLinks, true);
    await tester.pump();

    expect(links(_postWithLink), contains(_fullLink),
        reason: 'The posts already on screen should follow the setting');
  });

  testWidgets('Should show the links of a bio in full when the setting is on', (tester) async {
    final recorded = fixture('UserByScreenName', 'quax-tests');
    final bio =
        (recorded.body['data']['user']['result']['profile_bio']['entities']['description']['urls'] as List).first;
    bio['display_url'] = _cutOffLink;
    bio['expanded_url'] = 'https://$_fullLink';

    await openProfile(tester, 'quax-tests', 'quax_tests', quaxTestsId,
        profile: recorded, prefs: {optionShowFullLinks: true});

    expect(find.textContaining(_fullLink, findRichText: true), findsWidgets,
        reason: 'The links of the bio should follow the setting, like those of the posts');
  });

  testWidgets('Should show the website of a profile in full when the setting is on', (tester) async {
    final user =
        Twitter.parseProfile(fixture('UserByScreenName', 'quax-tests').body, 'https://x.com/quax_tests').user;
    user
      ..url = 'https://t.co/short'
      ..entities!.url = (UserEntityUrl()..urls = [_makeLong(Url()..url = 'https://t.co/short')]);

    await pumpInApp(tester, ProfileMetadata(user), prefs: {optionShowFullLinks: true});

    expect(find.text(_fullLink), findsOneWidget, reason: 'The website should follow the setting, like the links of the bio');
  });
}
