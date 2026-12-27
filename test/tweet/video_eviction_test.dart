import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/tweet/video_controller_pool.dart';
import 'package:quax/ui/kept_alive.dart';

import '../ui/pump_app.dart';

void main() {
  testWidgets('Should ask for a player again when it was taken back off screen', (tester) async {
    final pool = VideoControllerPool(maxSize: 1);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await pumpInApp(
      tester,
      MultiProvider(
        providers: [
          Provider<VideoControllerPool>.value(value: pool),
          ChangeNotifierProvider<VideoContextState>(create: (_) => VideoContextState(true)),
        ],
        child: ListView(
          controller: scroll,
          children: [
            KeptAlive(
              child: TweetVideo(
                username: 'quax',
                loop: true,
                alwaysPlay: true,
                disableControls: true,
                metadata: TweetVideoMetadata(1, null, () => Completer<TweetVideoUrls>().future),
                tweetId: 'gif',
              ),
            ),
            const SizedBox(height: 5000),
          ],
        ),
      ),
      settle: false,
    );
    Future<void> scrollTo(double offset) async {
      scroll.jumpTo(offset);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    expect(pool.contains('gif:0'), isTrue, reason: 'A GIF on the screen should have a player');
    await scrollTo(3000);
    pool.acquire('other:0', Object(), () => Completer<PooledVideo>().future).ignore();
    await tester.pump();
    await tester.pump();
    expect(pool.contains('gif:0'), isFalse, reason: 'The newer video should have taken the only player');

    await scrollTo(0);

    expect(pool.contains('gif:0'), isTrue, reason: 'Back on the screen, the GIF should not stay frozen');
  });
}
