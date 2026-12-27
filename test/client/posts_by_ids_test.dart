import 'package:flutter_test/flutter_test.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';

import '../fixture_client.dart';
import '../fixtures.dart';

void main() {
  void answerWith(Map<String, dynamic> body) {
    final recorded = fixture('TweetResultsByRestIds', 'vars-f66ee5', unstable: true);
    Twitter.client = FixtureTwitterClient({'TweetResultsByRestIds': answering(recorded, body)});
  }

  group('Twitter.getTweetsByIds()', () {
    test('Should keep the preview of a post for subscribers', () async {
      const id = '2105589900078641579';
      answerWith({
        'data': {
          'tweetResult': [fixture('TweetResultByRestId', id).body['data']['tweetResult']],
        },
      });

      final posts = await Twitter.getTweetsByIds([id]);
      expect(posts[id]?.isSubscriberPreview, isTrue, reason: 'X still shows the start of this post');
    });

    test('Should leave out a post X does not show', () async {
      answerWith({
        'data': {
          'tweetResult': [
            <String, dynamic>{},
            {
              'result': {'__typename': 'TweetUnavailable', 'reason': 'Suspended'},
            },
          ],
        },
      });

      expect(await Twitter.getTweetsByIds(['1', '2']), isEmpty, reason: 'The article then says they are unavailable');
    });

    test('Should fail when X answers with errors only', () async {
      answerWith(withXError(const {}, internalXError));

      expect(
        Twitter.getTweetsByIds(['1']),
        throwsA(isA<XApiError>()),
        reason: 'Posts X failed to send are not unavailable: the reader should be able to retry',
      );
    });
  });
}
