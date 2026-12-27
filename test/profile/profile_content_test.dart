import 'dart:io';

import 'package:extended_image/extended_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/profile/_follows.dart';
import 'package:quax/profile/_media_grid.dart';
import 'package:quax/profile/_tweets.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/tweet/_video_controls.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/user.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import 'pump_profile.dart';

const quaxTests2Id = '2095914123905118211';
const osemkaId = '3864149734';
const subscribersOnly = 'Post reserved for subscribers of @Osemka8';

/// The posts X only previews to non-subscribers, wherever they sit in a recorded body.
Iterable<Map<String, dynamic>> subscriberPreviews(Object? node) sync* {
  if (node is Map<String, dynamic>) {
    if (node['__typename'] == 'TweetPreviewDisplay' && node['tweet'] is Map<String, dynamic>) yield node['tweet'];
    for (final child in node.values) {
      yield* subscriberPreviews(child);
    }
  } else if (node is List) {
    for (final child in node) {
      yield* subscriberPreviews(child);
    }
  }
}

UserWithExtra userOf(String screenName) =>
    Twitter.parseProfile(fixture('UserByScreenName', screenName).body, 'https://x.com/$screenName').user;

/// Shows a profile tab under the state the profile screen gives it.
Future<void> openTab(WidgetTester tester, WidgetBuilder tab, Map<String, Fixture> fixtures) =>
    pumpScreen(
        tester,
        ChangeNotifierProvider(
            create: (_) => TweetContextState(true),
            child: Builder(builder: tab)),
        arguments: const Object(),
        fixtures: fixtures);

/// The space the shown tab leaves under its last post.
double spaceUnderTab(WidgetTester tester) =>
    tester.widget<BoxScrollView>(find.byWidgetPredicate((w) => w is BoxScrollView)).padding!.resolve(TextDirection.ltr).bottom;

Finder bannerOf(String userId) => find.byWidgetPredicate((widget) =>
    widget is ExtendedImage &&
    widget.image is ExtendedNetworkImageProvider &&
    (widget.image as ExtendedNetworkImageProvider).url.contains('profile_banners/$userId'));

Finder headerText(Finder finder) => find.descendant(of: find.byType(FlexibleSpaceBar), matching: finder);

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  group('Profile header', () {
    testWidgets('Should show a full profile: avatar, banner, bio with two links and a bare mention', (tester) async {
      await openProfile(tester, 'quax-tests', 'quax_tests', quaxTestsId);

      expect(headerText(find.text('QuaX Tests')), findsOneWidget, reason: 'The display name should head the profile');
      expect(headerText(find.text('@quax_tests')), findsOneWidget, reason: 'The handle should follow the name');
      expect(bannerOf(quaxTestsId), findsOneWidget, reason: 'The banner, read outside the legacy block, should be shown');
      expect(tester.widget<UserAvatar>(headerText(find.byType(UserAvatar))).uri, contains('YjqaAMdO'),
          reason: 'The avatar, read outside the legacy block, should be shown');
      final bio = tester.widget<SelectableText>(headerText(find.byType(SelectableText)));
      expect(bio.textSpan!.toPlainText(),
          '🧪 Throwaway account · QuaX parsing fixtures 🇫🇷\n  Nothing real, every post is a test case.\n'
          '  github.com/Teskann/QuaX · flutter.dev\n  Ping @jack',
          reason: 'The bio should show its links by their display URL, after emoji that shift the indices');
      final tappable = <String>[];
      bio.textSpan!.visitChildren((span) {
        if (span is TextSpan && span.recognizer != null) tappable.add(span.text!);
        return true;
      });
      expect(tappable, ['github.com/Teskann/QuaX', 'flutter.dev', '@jack'],
          reason: 'Both links should be tappable, and the mention too although X gives it no entity');
      expect(headerText(find.text('India')), findsOneWidget, reason: 'The location should be shown');
      expect(headerText(find.textContaining('0 followers', findRichText: true)), findsOneWidget,
          reason: 'The follower count should be shown');
      expect(find.byType(TweetTile), findsWidgets, reason: 'The posts tab should list the posts of the profile');
    });

    testWidgets('Should show a bare profile: default avatar, no banner, empty bio, zero followers', (tester) async {
      await openProfile(tester, 'quax-tests-2', 'quax_tests_2', quaxTests2Id);

      expect(headerText(find.text('Moluyts')), findsOneWidget, reason: 'The display name should head the profile');
      expect(headerText(find.text('@quax_tests_2')), findsOneWidget, reason: 'The handle should follow the name');
      expect(tester.widget<UserAvatar>(headerText(find.byType(UserAvatar))).uri, contains('default_profile'),
          reason: 'The default avatar X assigns should be shown');
      expect(bannerOf(quaxTests2Id), findsNothing, reason: 'A profile without banner should not try to load one');
      expect(headerText(find.byType(SelectableText)), findsNothing, reason: 'An empty bio should take no room');
      expect(headerText(find.textContaining('0 followers', findRichText: true)), findsOneWidget,
          reason: 'Zero followers should still be shown as a count');
      expect(find.byType(TweetTile), findsWidgets, reason: 'The posts tab should list the posts of the profile');
    });

    testWidgets('Should open a profile whose posts include subscriber-only previews', (tester) async {
      await openProfile(tester, 'osemka8', 'Osemka8', osemkaId, unstable: true);

      expect(find.byType(ErrorCard), findsNothing, reason: 'Subscriber-only previews used to fail the whole timeline');
      expect(headerText(find.text('@Osemka8')), findsOneWidget, reason: 'The profile should be shown');
      expect(find.byType(TweetTile), findsWidgets, reason: 'The posts tab should list the posts of the profile');
    });

    /// @quax_tests as X would send it with [changes], which no capture holds.
    Fixture quaxTestsWith(Map<String, dynamic> changes) {
      final recorded = fixture('UserByScreenName', 'quax-tests');
      final user = recorded.body['data']['user']['result'] as Map<String, dynamic>;
      return Fixture(recorded.path, {
        'body': {
          'data': {
            'user': {
              'result': {...user, ...changes}
            }
          }
        }
      });
    }

    testWidgets('Should show a profile whose website is not among its links', (tester) async {
      final other = {'url': 'https://t.co/other', 'display_url': 'other.dev', 'expanded_url': 'https://other.dev'};
      await openProfile(tester, 'quax-tests', 'quax_tests', quaxTestsId,
          profile: quaxTestsWith({
            'website': {'url': 'https://t.co/website'},
            'profile_bio': {
              'description': '',
              'entities': {
                'url': {'urls': [other]}
              }
            },
          }));

      expect(tester.takeException(), isNull, reason: 'A missing link should not break the header');
      expect(headerText(find.text('@quax_tests')), findsOneWidget, reason: 'The profile should be shown');
      expect(headerText(find.text('other.dev')), findsNothing, reason: 'This link is not the website of the profile');
    });

    testWidgets('Should show a bio that comes without its links', (tester) async {
      await openProfile(tester, 'quax-tests', 'quax_tests', quaxTestsId,
          profile: quaxTestsWith({
            'profile_bio': {'description': 'Only words'}
          }));

      expect(headerText(find.text('Only words')), findsOneWidget, reason: 'The bio can be read without its links');
    });

    testWidgets('Should say an unknown handle does not exist', (tester) async {
      await pumpScreen(tester, const ProfileScreen(),
          arguments: ProfileScreenArguments.fromScreenName('ce_pseudo_nexiste_pas_quax', null),
          fixtures: {'UserByScreenName': fixture('UserByScreenName', 'ce-pseudo-nexiste-pas-quax')});

      expect(find.byType(ErrorCard), findsOneWidget,
          reason: 'X answers {"data": {}} without errors, which should still end in an error');
      expect(find.textContaining('User not found'), findsWidgets, reason: 'The error should say the user does not exist');
    });
  });

  group('Protected profile', () {
    /// @quax_tests_2 as X sends it for a protected account, which no capture holds.
    Fixture protectedQuaxTests2({required bool followed}) {
      final recorded = fixture('UserByScreenName', 'quax-tests-2');
      final user = recorded.body['data']['user']['result'] as Map<String, dynamic>;
      return Fixture(recorded.path, {
        'body': {
          'data': {
            'user': {
              'result': {
                ...user,
                'privacy': {'protected': true},
                'relationship_perspectives': {...user['relationship_perspectives'] as Map, 'following': followed},
              }
            }
          }
        }
      });
    }

    Future<List<String>> openProtected(WidgetTester tester, {required bool followed}) async {
      final requested = <String>[];
      await openProfile(tester, 'quax-tests-2', 'quax_tests_2', quaxTests2Id,
          profile: protectedQuaxTests2(followed: followed), requested: requested);
      return requested;
    }

    testWidgets('Should say the posts are protected without asking X for them', (tester) async {
      final requested = await openProtected(tester, followed: false);

      expect(requested, ['UserByScreenName'],
          reason: 'X sends no timeline of a protected account to a non-follower, so none should be asked for');
      expect(find.text('Only approved followers can see @quax_tests_2’s posts.'), findsOneWidget,
          reason: 'The posts tab should say why it is empty');
      expect(find.byType(ErrorCard), findsNothing, reason: 'A protected account is not an error');
      expect(tester.widget<StatusCard>(find.byType(StatusCard)).level, StatusLevel.info,
          reason: 'The card should only inform, with the accent color rather than the error red');
      expect(headerText(find.text('@quax_tests_2')), findsOneWidget, reason: 'The profile header should still be shown');
    });

    testWidgets('Should show the posts of a protected account the viewer follows', (tester) async {
      final requested = await openProtected(tester, followed: true);

      expect(requested, contains('UserOriginalsTimeline'), reason: 'A follower can see the timeline, so it should be loaded');
      expect(find.byType(TweetTile), findsWidgets, reason: 'The posts tab should list the posts of the profile');
    });
  });

  group('Follows', () {
    for (final (operation, type, message) in [
      ('Followers', 'followers', 'This user does not have anyone following them!'),
      ('Following', 'following', 'This user does not follow anyone!'),
    ]) {
      testWidgets('Should say when the $type list is empty', (tester) async {
        await openTab(
            tester,
            (context) => profileFollowsScreen(context, userOf('quax-tests'), following: type == 'following'),
            {operation: fixture(operation, quaxTestsId)});

        expect(find.text(message), findsOneWidget, reason: 'An empty list should say so rather than stay blank');
        expect(find.byType(ErrorCard), findsNothing, reason: 'An empty list is not an error');
      });
    }
  });

  group('Videos and photos of a profile', () {
    Future<List<String>> openMedia(WidgetTester tester, String tab) async {
      final requested = <String>[];
      await openProfile(tester, 'quax-tests', 'quax_tests', quaxTestsId, requested: requested, more: {
        'UserVideoTimeline': fixture('UserVideoTimeline', quaxTestsId),
        'UserPhotoTimeline': fixture('UserPhotoTimeline', quaxTestsId),
      });
      await tapTab(tester, tab);
      await pumpUntilLoaded(tester);
      return requested;
    }

    testWidgets('Should show the videos in their own tab, without loading the photos', (tester) async {
      final requested = await openMedia(tester, 'Videos');

      expect(find.byType(PosterPlayButton), findsNWidgets(4), reason: 'The account has four videos');
      expect(requested.where((request) => request.contains('UserVideoTimeline')), isNotEmpty,
          reason: 'The videos come from their own request');
      expect(requested.where((request) => request.contains('UserPhotoTimeline')), isEmpty,
          reason: 'Going past the Photos tab should not cost a request to X');
    });

    testWidgets('Should show the photos in their own tab', (tester) async {
      await openMedia(tester, 'Photos');

      expect(find.byType(PosterPlayButton), findsNothing,
          reason: 'The photos should not carry the videos of the mixed post that X sends whole');
      expect(find.byType(ExtendedImage), findsWidgets, reason: 'The photos of the account should fill the grid');
    });
  });

  group('Profile views', () {
    testWidgets('Should show the replies tab with its threads, the next page being empty', (tester) async {
      final chains = profileTimeline('UserRepliesTimeline', quaxTestsId);
      await pumpChains(tester, chains);

      expectEveryTweetRendered(chains);
      expect(chains.where((chain) => chain.tweets.length > 1), isNotEmpty,
          reason: 'The replies tab is where threads come from');
      expect(profileTimeline('UserRepliesTimeline', '$quaxTestsId-page2'), isEmpty,
          reason: 'The last page holds no tweet and should not fail');
    });

    testWidgets('Should say the media tab of an account without media is empty', (tester) async {
      await openTab(tester, (_) => ProfileMediaGrid(user: userOf('quax-tests-2'), kind: MediaKind.videos),
          {'UserVideoTimeline': fixture('UserVideoTimeline', quaxTests2Id)});

      expect(find.text('No videos'), findsOneWidget,
          reason: 'An empty media tab should say so rather than stay blank');
    });

    testWidgets('Should say the replies tab of an account that only quoted is empty', (tester) async {
      await openTab(
          tester,
          (_) => ProfileTweets(
              user: userOf('quax-tests-2'), type: 'profile', includeReplies: true, pinnedTweets: const []),
          {'UserTweetsAndReplies': fixture('UserRepliesTimeline', quaxTests2Id)});

      expect(find.text("Couldn't find any posts by this user!"), findsOneWidget,
          reason: 'An empty replies tab should say so rather than stay blank');
    });

    testWidgets('Should keep the end of every tab above the navigation bar', (tester) async {
      // In physical pixels, on the 2.625 screen of pumpScreen()
      tester.view.padding = const FakeViewPadding(bottom: 126);

      await openTab(tester, (_) => ProfileMediaGrid(user: userOf('quax-tests'), kind: MediaKind.videos),
          {'UserVideoTimeline': fixture('UserVideoTimeline', quaxTestsId)});
      expect(spaceUnderTab(tester), greaterThanOrEqualTo(48),
          reason: 'The navigation bar should not cover the last media');

      await openTab(
          tester,
          (_) => ProfileTweets(
              user: userOf('quax-tests'), type: 'profile', includeReplies: false, pinnedTweets: const []),
          {'UserOriginalsTimeline': fixture('UserOriginalsTimeline', quaxTestsId)});
      expect(spaceUnderTab(tester), greaterThanOrEqualTo(48), reason: 'The navigation bar should not cover the last post');
    });

    testWidgets('Should show reposts with who reposted them', (tester) async {
      final chains = profileTimeline('UserRepostsTimeline', quaxTests2Id);
      await pumpChains(tester, chains);

      expectEveryTweetRendered(chains);
      expect(tweetsOf(chains).where((tweet) => tweet.retweetedStatusWithCard != null), isNotEmpty,
          reason: 'This view is the only place a retweeted_status_result shows up');
      expect(find.textContaining('Moluyts reposted', findRichText: true), findsWidgets,
          reason: 'A repost should name the account that reposted it');
    });

    testWidgets('Should show no repost for an account that has none', (tester) async {
      final chains = profileTimeline('UserRepostsTimeline', quaxTestsId);
      await pumpChains(tester, chains);

      expect(chains, isEmpty, reason: 'An account without reposts should yield no tweet, and no failure');
    });

    testWidgets('Should show posts, reposts and replies of the quieter account', (tester) async {
      final chains = profileTimeline('UserTweetsAndReplies', quaxTests2Id);
      await pumpChains(tester, chains);

      expectEveryTweetRendered(chains);
      expect(tweetsOf(chains), isNotEmpty, reason: 'The All view should list the posts of the account');
    });

    testWidgets('Should show the four-video and mixed-media posts in the All view', (tester) async {
      final chains = profileTimeline('UserTweetsAndReplies', quaxTestsId);
      await pumpChains(tester, chains);

      expectEveryTweetRendered(chains);
      expect(mediaOf('2095920215234138129').map((media) => media.type), ['video', 'video', 'video', 'video'],
          reason: 'The four-video post should keep its four videos in a timeline');
      expect(mediaOf('2095920289687150903').map((media) => media.type), ['photo', 'photo', 'video', 'video'],
          reason: 'The mixed post should tell photos from videos in a timeline too');
    });

    testWidgets('Should show subscriber-only previews as truncated posts marked as such', (tester) async {
      final previews = {
        for (final tweet in subscriberPreviews(fixture('UserOriginalsTimeline', osemkaId, unstable: true).body))
          tweet['rest_id'] as String: tweet['text'] as String,
      };
      final plain = previews.entries.firstWhere((preview) => !preview.value.contains(RegExp(r'[@#$]|http')));
      final chains = profileTimeline('UserOriginalsTimeline', osemkaId, unstable: true);
      await pumpChains(tester, chains);

      expectEveryTweetRendered(chains);
      expect(previews, isNotEmpty, reason: 'The recording should hold subscriber-only previews, or this test proves nothing');
      expect(visibleText(plain.key), plain.value,
          reason: 'X only sends the beginning of a subscriber-only post, which should be shown as is');
      for (final id in previews.keys) {
        expect(find.descendant(of: tweetTile(id), matching: find.text(subscribersOnly)), findsOneWidget,
            reason: 'The preview $id should say why the post is cut, inside a thread too');
      }
      expect(find.text(subscribersOnly), findsNWidgets(previews.length), reason: 'Only previews should be marked');
      expect(chains.where((chain) => chain.tweets.length > 1), isNotEmpty,
          reason: 'Threads of the posts tab, named profile-originals-conversation, should be kept');
    });

    testWidgets('Should drop the link X cut at the end of a subscriber-only preview', (tester) async {
      final cut = subscriberPreviews(fixture('UserOriginalsTimeline', osemkaId, unstable: true).body)
          .where((tweet) => (tweet['text'] as String).contains(RegExp(r'(^|[\s(])ht\S*…$')))
          .map((tweet) => tweet['rest_id'] as String)
          .toList();
      await pumpChains(tester, profileTimeline('UserOriginalsTimeline', osemkaId, unstable: true));

      expect(cut, isNotEmpty, reason: 'The recording should hold a preview cut in a link, or this test proves nothing');
      for (final id in cut) {
        expect(visibleText(id), isNot(contains(RegExp(r'\bht\S*…$'))),
            reason: 'X sends no entity for the link it cut in preview $id, so its stub should not be shown');
        expect(visibleText(id), endsWith('…'), reason: 'Preview $id should still read as cut');
      }
    });

    for (final (scenario, name) in [
      ('Most recent', quaxTestsId),
      ('Popular', '$quaxTestsId-c36f6d'),
    ]) {
      testWidgets('Should show the posts of the profile sorted by $scenario', (tester) async {
        final chains = profileTimeline('UserOriginalsTimeline', name);
        await pumpChains(tester, chains);

        expectEveryTweetRendered(chains);
        expect(tweetsOf(chains), isNotEmpty, reason: 'The profile timeline should list its posts');
      });
    }
  });
}
