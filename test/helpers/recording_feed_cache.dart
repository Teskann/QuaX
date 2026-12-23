import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/group/feed_cache.dart';

/// Notes the writes of the background refresh, for tests in fakeAsync, where sqflite never answers.
class RecordingFeedCache extends Fake implements FeedCache {
  final Map<String, RefreshTimes> times;
  final List<({String hash, TweetStatus page})> firstPages = [];
  final List<({String hash, DateTime at, bool hasUnrelatedPosts})> refreshed = [];
  final List<({String hash, DateTime at})> failedAttempts = [];

  RecordingFeedCache({this.times = const {}});

  @override
  Future<Map<String, RefreshTimes>> refreshTimes() async => times;

  @override
  Future<void> storeFirstPage(String hash, TweetStatus firstPage) async =>
      firstPages.add((hash: hash, page: firstPage));

  @override
  Future<void> recordRefreshed(String hash, DateTime at, {required bool hasUnrelatedPosts}) async =>
      refreshed.add((hash: hash, at: at, hasUnrelatedPosts: hasUnrelatedPosts));

  @override
  Future<void> recordFailedAttempt(String hash, DateTime at) async => failedAttempts.add((hash: hash, at: at));
}
