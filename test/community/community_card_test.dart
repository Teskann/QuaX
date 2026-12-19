import 'dart:io';

import 'package:extended_image/extended_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/community/community.dart';
import 'package:quax/community/community_screen.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/_card.dart';

import '../pump_route.dart';
import '../tweet/card_fixtures.dart';
import '../ui/fake_images.dart';

Map<String, dynamic> _details(Map<String, dynamic> unified) => unified['component_objects']['details_1']['data'];

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  final tweet = detailTweet(communityCardTweet, unstable: true);
  final unified = unifiedOf(tweet.card!);

  group('Community.fromUnifiedCard()', () {
    test('Should read the community, its banner and its members from the card', () {
      final community = Community.fromUnifiedCard(unified)!;

      expect(community.id, '1472249315724771329', reason: 'The card should open the community it links to');
      expect(community.name, _details(unified)['name']['content'], reason: 'The card shows the name of the community');
      expect(community.memberCount, _details(unified)['member_count'], reason: 'The card shows the number of members');
      expect(
        community.bannerUrl,
        unified['media_entities']['media_1']['media_url_https'],
        reason: 'The banner of the community is the media of the card',
      );
      expect(
        community.memberAvatarUrls,
        hasLength((_details(unified)['members_facepile'] as List).length),
        reason: 'Each member of the facepile has a picture among the users of the card',
      );
      expect(community.memberAvatarUrls, everyElement(startsWith('https://')), reason: 'The pictures are links');
    });

    test('Should skip the members the card does not describe', () {
      final card = withUnified(tweet.card!, (unified) => unified.remove('users'));

      expect(
        Community.fromUnifiedCard(unifiedOf(card))!.memberAvatarUrls,
        isEmpty,
        reason: 'A member without a picture cannot be drawn in the facepile',
      );
    });

    test('Should find the members whose ids X sends as numbers', () {
      final card = withUnified(tweet.card!, (unified) {
        final details = _details(unified);
        details['members_facepile'] = (details['members_facepile'] as List).map((id) => int.parse(id)).toList();
      });

      expect(
        Community.fromUnifiedCard(unifiedOf(card))!.memberAvatarUrls,
        hasLength((_details(unified)['members_facepile'] as List).length),
        reason: 'The users of the card are keyed by the text of their id',
      );
    });

    test('Should not throw on fields of an unexpected type', () {
      final card = withUnified(tweet.card!, (unified) {
        final details = _details(unified);
        details['name'] = 'Flutter';
        details['member_count'] = '20765';
        unified['media_entities']['media_1']['media_url_https'] = 42;
        unified['users'] = [];
      });
      final community = Community.fromUnifiedCard(unifiedOf(card))!;

      expect(
        [community.name, community.memberCount, community.bannerUrl, community.memberAvatarUrls],
        ['', 0, null, []],
        reason: 'A field X sends in another shape should be left out, not break the card',
      );
    });

    test('Should give nothing when the details of the card are not an object', () {
      final card = withUnified(tweet.card!, (unified) => unified['component_objects']['details_1']['data'] = 'Flutter');

      expect(Community.fromUnifiedCard(unifiedOf(card)), isNull, reason: 'Details in another shape cannot be read');
    });

    test('Should give nothing when the card does not link to a community', () {
      final withoutDestination = withUnified(tweet.card!, (unified) => unified.remove('destination_objects'));
      final toAnotherPage = withUnified(tweet.card!, (unified) {
        unified['destination_objects'][_details(unified)['destination']]['data']['url_data']['url'] =
            'https://x.com/i/lists/1';
      });

      expect(
        Community.fromUnifiedCard(unifiedOf(withoutDestination)),
        isNull,
        reason: 'A card without destination has no community to open',
      );
      expect(
        Community.fromUnifiedCard(unifiedOf(toAnotherPage)),
        isNull,
        reason: 'A card that leads elsewhere is not a community',
      );
    });
  });

  group('CommunityCard', () {
    Future<List<Route<dynamic>>> pumpCard(
      WidgetTester tester, {
      Map<String, dynamic>? card,
      Map<String, dynamic> prefs = const {},
    }) => pumpRoute(
      tester,
      SingleChildScrollView(
        child: TweetCard(tweet: tweet, card: card ?? tweet.card),
      ),
      const RouteSettings(name: Navigator.defaultRouteName),
      prefs: prefs,
    );

    Finder banner() => find.byWidgetPredicate(
      (w) =>
          w is ExtendedImage &&
          w.image is ExtendedNetworkImageProvider &&
          (w.image as ExtendedNetworkImageProvider).url == Community.fromUnifiedCard(unified)!.bannerUrl,
    );

    testWidgets('Should show the name and the number of members of a shared community', (tester) async {
      await pumpCard(tester);

      expect(find.text(_details(unified)['name']['content']), findsOneWidget, reason: 'The card names the community');
      expect(
        find.textContaining('Members', findRichText: true),
        findsOneWidget,
        reason: 'The card says how many members the community has',
      );
      expect(
        find.textContaining("isn't supported yet"),
        findsNothing,
        reason: 'A shared community is a supported card',
      );
      expect(banner(), findsOneWidget, reason: 'The card shows the banner of the community');
    });

    testWidgets('Should hide the banner when images are disabled', (tester) async {
      await pumpCard(tester, prefs: {optionImageQuality: 'disabled'});

      expect(banner(), findsNothing, reason: 'No image should load when the user disabled them');
      expect(
        find.text(_details(unified)['name']['content']),
        findsOneWidget,
        reason: 'The rest of the card still shows without its banner',
      );
    });

    for (final (target, finder) in [
      ('card', () => find.text(_details(unified)['name']['content'])),
      ('button', () => find.widgetWithText(FilledButton, 'View community')),
    ]) {
      testWidgets('Should open the community in the app when its $target is tapped', (tester) async {
        final pushed = await pumpCard(tester);

        await tester.tap(finder());
        await pumpTransition(tester);

        expect(pushed.single.settings.name, routeCommunity, reason: 'The $target opens the community screen');
        expect(
          (pushed.single.settings.arguments as CommunityScreenArguments).id,
          '1472249315724771329',
          reason: 'The $target opens the community the post shares',
        );
      });
    }

    testWidgets('Should say a shared community without link is not supported', (tester) async {
      await pumpCard(tester, card: withUnified(tweet.card!, (unified) => unified.remove('destination_objects')));

      expect(
        find.textContaining("isn't supported yet"),
        findsOneWidget,
        reason: 'A community that cannot be opened falls back to the unsupported card',
      );
    });
  });
}
