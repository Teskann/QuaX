import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/profile/_saved.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/user.dart';

import '../group/open_feed.dart';
import '../tweet/pump_tweets.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'pump_profile.dart';

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());
  useFreshDatabase();

  testWidgets('Should list the saved posts of the profile only, and drop the one no longer saved', (tester) async {
    final posts = tweetsOf(profileTimeline('UserOriginalsTimeline', quaxTestsId)).take(2).toList();
    await tester.runAsync(() async {
      final database = await Repository.writable();
      for (final (id, user, post) in [
        (posts.first.idStr, quaxTestsId, posts.first),
        (posts.last.idStr, 'someone else', posts.last),
      ]) {
        await database.insert(tableSavedTweet, {'id': id, 'user_id': user, 'content': jsonEncode(post.toJson())});
      }
    });
    await pumpInApp(
      tester,
      withAppModels(
        ChangeNotifierProvider(
          create: (_) => TweetContextState(false),
          child: ProfileSaved(user: UserWithExtra.fromArguments(idStr: quaxTestsId, screenName: 'quax_tests')),
        ),
      ),
      settle: false,
    );
    final saved = tester.element(find.byType(ProfileSaved)).read<SavedTweetModel>();
    await tester.runAsync(saved.listSavedTweets);
    await settleFeed(tester);

    expect(
      tester.widgetList<TweetTile>(find.byType(TweetTile)).map((tile) => tile.tweet.idStr),
      [posts.first.idStr],
      reason: 'Only the saved post of this account belongs to its profile',
    );

    await tester.runAsync(() => saved.deleteSavedTweet(posts.first.idStr!));
    await settleFeed(tester);

    expect(find.byType(TweetTile), findsNothing, reason: 'The post is not saved anymore');
    expect(find.text("You haven't saved any posts yet!"), findsOneWidget, reason: 'An empty list should say so');
  });
}
