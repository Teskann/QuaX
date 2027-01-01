import 'dart:convert';

import 'package:quax/client/client.dart';
import 'package:quax/database/repository.dart';

import '../fixtures.dart';

const photoPost = '2095918690092884214';
const gifPost = '2095918535159472442';
const photosAndVideosPost = '2095920289687150903';
const linkPost = '2095914582808117532';
const escapedPost = '2095921599056658635';
const quotePost = '2095923354242834733';

/// The recorded post [id], as the app stores it.
String storedContent(String id) =>
    jsonEncode(Twitter.parseTweetDetail(fixture('TweetDetail', id).body).chains.first.tweets.first.toJson());

({String id, String title, String content}) savedArticle() {
  final post = Twitter.parseTweetDetail(
    fixture('TweetDetail', '2011957172821737574', unstable: true).body,
  ).chains.first.tweets.first;
  return (id: post.idStr!, title: post.article!.title, content: jsonEncode(post.toJson()));
}

Future<void> saveArticle() async {
  final (:id, title: _, :content) = savedArticle();
  final database = await Repository.writable();
  await database.insert(tableSavedTweet, {'id': id, 'content': content, 'saved_at': '2026-12-01 09:00:00'});
}

/// Saves the recorded posts [ids] one after the other, a minute apart.
Future<void> saveRecordedPosts(List<String> ids, {String? folder}) async {
  final database = await Repository.writable();
  for (final (minute, id) in ids.indexed) {
    await database.insert(tableSavedTweet, {
      'id': id,
      'content': storedContent(id),
      'saved_at': '2026-12-01 10:${'$minute'.padLeft(2, '0')}:00',
    });
    if (folder != null) await database.insert(tableSavedTweetFolderMember, {'folder_id': folder, 'tweet_id': id});
  }
}

Future<void> likePost(String id) async {
  final database = await Repository.writable();
  await database.insert(tableLikedTweet, {'id': id, 'content': storedContent(id)});
}
