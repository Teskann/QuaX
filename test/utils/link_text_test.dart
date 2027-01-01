import 'package:dart_twitter_api/twitter_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/client.dart';
import 'package:quax/utils/link_text.dart';

import '../fixtures.dart';

Url _link(String shown, String? full) => Url()
  ..displayUrl = shown
  ..expandedUrl = full
  ..url = 'https://t.co/short';

/// Every node of a recorded body that holds [key].
Iterable<Map<String, dynamic>> _nodesWith(String key, Object? node) sync* {
  if (node is Map<String, dynamic>) {
    if (node.containsKey(key)) yield node;
    yield* node.values.expand((child) => _nodesWith(key, child));
  } else if (node is List) {
    yield* node.expand((child) => _nodesWith(key, child));
  }
}

void main() {
  test('Should put back the end of every recorded link that X cut off', () {
    final links = fixturesOf('TweetDetail')
        .expand((recorded) => _nodesWith('display_url', recorded.body))
        .where((node) => node['type'] == null && '${node['display_url']}'.endsWith('…'))
        .map(Url.fromJson)
        .toList();

    expect(links, isNotEmpty, reason: 'The recorded posts should hold links that X cut off');
    for (final link in links) {
      final shown = linkText(link, full: true)!;
      expect(shown, startsWith(link.displayUrl!.replaceAll('…', '')),
          reason: '${link.displayUrl} should still start the same');
      expect(link.expandedUrl, endsWith(shown), reason: '${link.displayUrl} should show the end of its address');
    }
  });

  test('Should leave a link that X did not cut off as it is', () {
    expect(linkText(_link('flutter.dev', 'https://flutter.dev'), full: true), 'flutter.dev',
        reason: 'A short link already shows in full');
  });

  test('Should keep the words of a link that shows no address', () {
    expect(linkText(_link('Find out more', 'https://x.com/i/flow/join-birdwatch'), full: true), 'Find out more',
        reason: 'The words are what the author wrote, not a cut off address');
  });

  test('Should keep the cut off link when its full address is unknown', () {
    expect(linkText(_link('bylinetimes.com/2026/02/24/exc…', 'https://t.co/0jzScQ20ky'), full: true),
        'bylinetimes.com/2026/02/24/exc…',
        reason: 'A t.co address tells less than the cut off link');
    expect(linkText(_link('bylinetimes.com/2026/02/24/exc…', null), full: true), 'bylinetimes.com/2026/02/24/exc…',
        reason: 'Without any address, nothing can be put back');
  });

  test('Should read the full address of the links of a community note', () {
    const cutOff = 'serverpod.dev/blog/flutter-3…';
    final note = TweetWithCard.rearrangeBirdwatch({
      'text': cutOff,
      'entities': [
        {
          'fromIndex': 0,
          'toIndex': cutOff.length,
          'ref': {
            'type': 'TimelineUrl',
            'url': 'https://t.co/short',
            'urlType': 'ExternalUrl',
            'expandedUrl': 'https://serverpod.dev/blog/flutter-3d-game',
          },
        },
      ],
    });
    final url = Url.fromJson((note['entities']['urls'] as List).single as Map<String, dynamic>);

    expect(linkText(url, full: true), 'serverpod.dev/blog/flutter-3d-game',
        reason: 'The note should show where its link leads, not a t.co address');
  });
}
