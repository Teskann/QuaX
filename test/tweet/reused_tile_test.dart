import 'package:dart_twitter_api/twitter_api.dart' show User;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/tweet/_like_button.dart';
import 'package:quax/tweet/conversation.dart';

import '../ui/pump_app.dart';
import 'pump_tweets.dart';

TweetWithCard _post(String id) => TweetWithCard()
  ..idStr = id
  ..fullText = 'Post $id'
  ..displayTextRange = [0, 5 + id.length]
  ..replyCount = 0
  ..retweetCount = 0
  ..quoteCount = 0
  ..favoriteCount = int.parse(id)
  ..user = (User()
    ..idStr = '1'
    ..name = 'QuaX'
    ..screenName = 'quax');

class _RecordedLikes extends LikedTweetModel {
  final liked = <String>[];

  @override
  Future<void> likeTweet(String id, String? user, Map<String, dynamic> content) async => liked.add(id);
}

class _RecordedSaves extends SavedTweetModel {
  final saved = <String>[];

  @override
  Future<void> saveTweet(String id, String? user, Map<String, dynamic> content, {String? folderId}) async =>
      saved.add(id);
}

void main() {
  late _RecordedLikes likes;
  late _RecordedSaves saves;

  /// Shows the post 42, then the post 99 above it, in the tile that showed 42.
  Future<void> pumpNewPostAbove(WidgetTester tester) async {
    likes = _RecordedLikes();
    saves = _RecordedSaves();
    final ids = ValueNotifier(['42']);
    addTearDown(ids.dispose);
    await pumpInApp(
      tester,
      withAppModels(
        MultiProvider(
          providers: [
            Provider<LikedTweetModel>.value(value: likes),
            Provider<SavedTweetModel>.value(value: saves),
          ],
          child: ValueListenableBuilder(
            valueListenable: ids,
            builder: (_, ids, _) => ListView.builder(
              itemCount: ids.length,
              itemBuilder: (_, index) =>
                  TweetConversation(id: ids[index], username: null, isPinned: false, tweets: [_post(ids[index])]),
            ),
          ),
        ),
      ),
      settle: false,
    );
    ids.value = ['99', '42'];
    await tester.pump();
  }

  testWidgets('Should like the post shown when a new one takes its tile', (tester) async {
    await pumpNewPostAbove(tester);

    expect(
      find.descendant(of: tweetTile('99'), matching: find.text('99')),
      findsOneWidget,
      reason: 'The count of likes should be the one of the new post',
    );
    await tester.tap(find.byType(LikeButton).first);
    await tester.pump();

    expect(likes.liked, ['99'], reason: 'The heart of a post should never like another one');
  });

  testWidgets('Should save the post shown when a new one takes its tile', (tester) async {
    await pumpNewPostAbove(tester);

    await tester.tap(find.byIcon(Icons.bookmark_border).first);
    await tester.pump();

    expect(saves.saved, ['99'], reason: 'The bookmark of a post should never save another one');
  });
}
