import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/tweet/conversation.dart';
import 'package:quax/tweet/video_controller_pool.dart';

import '../fixtures.dart';
import '../ui/fake_images.dart';
import '../ui/pump_app.dart';
import 'pump_tweets.dart';

final _videos = Twitter.parseSearchTimeline(
  fixture('SearchTimeline', 'from-flutterdev-filter-videos', unstable: true).body,
).chains.where((chain) => chain.tweets.single.extendedEntities?.media?.first.type == 'video').toList();

void main() {
  setUpAll(() => HttpOverrides.global = FakeImageHttpOverrides());

  testWidgets('Should play the video of the post that takes the place of another one in a list', (tester) async {
    Future<void> show(TweetChain chain) async {
      await ignoringOverflow(() async {
        await pumpInApp(
          tester,
          withAppModels(TweetConversation(id: chain.id, username: null, isPinned: false, tweets: chain.tweets)),
          settle: false,
          prefs: {optionMediaDefaultAutoPlay: true},
        );
        await tester.pump(const Duration(seconds: 1));
      });
    }

    await show(_videos[0]);
    final pool = tester.element(find.byType(TweetVideo)).read<VideoControllerPool>();
    expect(pool.contains('${_videos[0].id}:0'), isTrue, reason: 'The first post plays its own video');

    await show(_videos[1]);

    expect(pool.contains('${_videos[1].id}:0'), isTrue, reason: 'The new post must not keep the video of the old one');
  });
}
