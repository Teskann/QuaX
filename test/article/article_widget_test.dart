import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/article/article.dart';
import 'package:quax/article/article_widget.dart';
import 'package:quax/status.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/ui/errors.dart';

import '../fixtures.dart';
import '../tweet/pump_tweets.dart';
import '../ui/pump_app.dart';

Map<String, dynamic> block(String type, String text, {List<Map<String, dynamic>> links = const []}) => {
  'type': type,
  'text': text,
  'entityRanges': links,
};

Map<String, dynamic> atomic(int entity) => block(
  'atomic',
  ' ',
  links: [
    {'key': entity, 'offset': 0, 'length': 1},
  ],
);

Map<String, dynamic> videoEntity(String key, String mediaId) => {
  'key': key,
  'value': {
    'type': 'MEDIA',
    'data': {
      'mediaItems': [
        {'mediaId': mediaId},
      ],
    },
  },
};

Map<String, dynamic> video(String id) => {
  'media_id': id,
  'media_info': {
    'preview_image': {'original_img_url': 'https://pbs.twimg.com/$id.jpg'},
    'variants': <dynamic>[],
  },
};

Article article(List<Map<String, dynamic>> blocks) => Article.fromGraphqlJson({
  'title': 'The title',
  'content_state': {
    'blocks': blocks,
    'entityMap': [
      {
        'key': '0',
        'value': {
          'type': 'LINK',
          'data': {'url': 'https://flutter.dev'},
        },
      },
      videoEntity('1', 'first'),
      videoEntity('2', 'second'),
    ],
  },
  'media_entities': [video('first'), video('second')],
});

Future<void> open(WidgetTester tester, List<Map<String, dynamic>> blocks) => pumpInApp(
  tester,
  SingleChildScrollView(
    child: ArticleWidget(
      article: article(blocks),
      username: 'flutterdev',
      expand: true,
      onTap: null,
      bottomBar: const Text('The buttons'),
    ),
  ),
);

/// The style of [text] in the article, whichever span holds it.
TextStyle styleOf(WidgetTester tester, String text) {
  TextStyle? style;
  for (final widget in tester.widgetList<Text>(find.byType(Text))) {
    widget.textSpan?.visitChildren((span) {
      if (span is TextSpan && span.text == text) style = span.style;
      return style == null;
    });
  }
  return style!;
}

void main() {
  testWidgets('Should write the text of an article as large as an opened post', (tester) async {
    await open(tester, [block('unstyled', 'A paragraph'), block('unordered-list-item', 'An item')]);

    expect(styleOf(tester, 'A paragraph').fontSize, 18, reason: 'A paragraph should be as large as an opened post');
    expect(styleOf(tester, 'An item').fontSize, 18, reason: 'An item of a list should be as large as a paragraph');
  });

  testWidgets('Should tell the levels of headings apart', (tester) async {
    await open(tester, [
      block('header-one', 'First'),
      block('header-two', 'Second'),
      block('header-three', 'Third'),
      block('unstyled', 'Text'),
    ]);

    final sizes = ['First', 'Second', 'Third', 'Text'].map((text) => styleOf(tester, text).fontSize!).toList();
    expect(sizes, [
      24,
      22,
      20,
      18,
    ], reason: 'Each level should be smaller than the one above, and larger than the text');
  });

  testWidgets('Should number each list from 1', (tester) async {
    await open(tester, [
      block('ordered-list-item', 'a'),
      block('ordered-list-item', 'b'),
      block('unstyled', 'between'),
      block('ordered-list-item', 'c'),
    ]);

    expect(find.text('1.'), findsNWidgets(2), reason: 'A list after a paragraph should start again from 1');
    expect(find.text('2.'), findsOneWidget, reason: 'Items that follow each other should be counted');
  });

  testWidgets('Should show a link in color, without underline', (tester) async {
    await open(tester, [
      block(
        'unstyled',
        'See Flutter',
        links: [
          {'key': 0, 'offset': 4, 'length': 7},
        ],
      ),
    ]);

    expect(styleOf(tester, 'Flutter').decoration, isNull, reason: 'Links are not underlined elsewhere in the app');
    expect(styleOf(tester, 'Flutter').color, isNot(styleOf(tester, 'See ').color), reason: 'A link should stand out');
    TapGestureRecognizer? tap;
    tester.widget<Text>(find.textContaining('Flutter')).textSpan!.visitChildren((span) {
      if (span is TextSpan && span.text == 'Flutter') tap = span.recognizer as TapGestureRecognizer?;
      return true;
    });
    expect(tap, isNotNull, reason: 'A link should react to a tap');
  });

  testWidgets('Should show the buttons of the post under the title, like X', (tester) async {
    await open(tester, [block('unstyled', 'A paragraph')]);

    final top = tester.getTopLeft(find.text('The buttons')).dy;
    expect(
      top,
      greaterThan(tester.getTopLeft(find.text('The title')).dy),
      reason: 'The buttons should follow the title',
    );
    expect(top, lessThan(tester.getTopLeft(find.text('A paragraph')).dy), reason: 'The text should come after them');
  });

  testWidgets('Should join the paragraphs of a quote', (tester) async {
    await open(tester, [
      block('blockquote', 'First'),
      block('blockquote', 'Second'),
      block('unstyled', 'between'),
      block('blockquote', 'Other'),
    ]);

    final bars = find.byWidgetPredicate((widget) => widget is Container && widget.constraints?.maxWidth == 3);
    expect(bars, findsNWidgets(2), reason: 'Paragraphs that follow each other are one quote, with one bar');
  });

  testWidgets('Should copy each paragraph and each item on its own line', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'] as String;
      return null;
    });
    await open(tester, [
      block('unstyled', 'First paragraph.'),
      block('unstyled', 'Second'),
      block('ordered-list-item', 'Item'),
    ]);

    final text = tester.element(find.text('Second'));
    Actions.invoke(text, const SelectAllTextIntent(SelectionChangedCause.keyboard));
    Actions.invoke(text, CopySelectionTextIntent.copy);
    await tester.pump();

    expect(copied, 'First paragraph.\nSecond\nItem', reason: 'The copied text should read like the article');
  });

  testWidgets('Should give each video its own shared player', (tester) async {
    await pumpInApp(
      tester,
      withAppModels(
        SingleChildScrollView(
          child: ArticleWidget(
            article: article([atomic(1), atomic(2)]),
            username: 'flutterdev',
            expand: true,
            onTap: null,
          ),
        ),
      ),
      settle: false,
    );

    expect(tester.widgetList<TweetVideo>(find.byType(TweetVideo)).map((video) => video.tweetId), [
      'first',
      'second',
    ], reason: 'Without an id, a video keeps playing while another one starts. With the same one, both show one video');
  });

  group('A recorded article that embeds posts', () {
    const id = '2011957172821737574';
    final posts = fixture('TweetResultsByRestIds', 'vars-f66ee5', unstable: true);

    Future<List<Uri>> openArticle(WidgetTester tester, {bool withPosts = true}) async {
      final requested = <Uri>[];
      await ignoringOverflow(
        () => pumpScreen(
          tester,
          const StatusScreen(),
          arguments: StatusScreenArguments(id: id, username: null),
          fixtures: {
            'TweetDetail': fixture('TweetDetail', id, unstable: true),
            if (withPosts) 'TweetResultsByRestIds': posts,
          },
          requestedUris: requested,
        ),
      );
      return requested;
    }

    Finder embedded() => find.byWidgetPredicate((widget) => widget is TweetTile && widget.isQuotedTweet);

    testWidgets('Should show each post, all loaded by the request of the website', (tester) async {
      final requested = await openArticle(tester);

      final ids = posts.variables['tweetIds'] as List<dynamic>;
      expect(
        tester.widgetList<TweetTile>(embedded()).map((tile) => tile.tweet.idStr),
        ids,
        reason: 'Every embedded post should show, in the order of the article',
      );
      final request = requested.singleWhere((uri) => uri.path.endsWith('TweetResultsByRestIds'));
      expect(request.pathSegments, contains(posts.queryId), reason: 'X only answers the current query');
      expect(
        jsonDecode(request.queryParameters['variables']!),
        posts.variables,
        reason: 'The request should look like the one of the website',
      );
    });

    testWidgets('Should keep the article readable when its posts do not load', (tester) async {
      await openArticle(tester, withPosts: false);

      expect(find.byType(ErrorCard), findsOneWidget, reason: 'One card should say that the posts did not load');
      final article = tester.widget<ArticleWidget>(find.byType(ArticleWidget).first).article;
      final texts = article.textParts.map((part) => part.inlineSpan.toPlainText());
      expect(
        find.text(texts.firstWhere((text) => text.trim().isNotEmpty), findRichText: true),
        findsWidgets,
        reason: 'The text should still be there',
      );
    });

    testWidgets('Should go through every photo of the article full screen', (tester) async {
      await openArticle(tester);

      final photos = find.byWidgetPredicate((widget) => widget is TweetMedia && widget.fullScreenMedia != null);
      final last = tester.widget<TweetMedia>(photos.last);
      await ignoringOverflow(() async {
        await tester.ensureVisible(photos.last);
        await tester.pump();
        await tester.tap(photos.last);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      });

      final viewer = tester.widget<TweetMediaView>(find.byType(TweetMediaView));
      expect(viewer.media.length, greaterThan(1), reason: 'The other photos of the article should be a swipe away');
      expect(viewer.initialIndex, greaterThan(0), reason: 'The cover comes first, so this photo should not');
      expect(viewer.media[viewer.initialIndex], last.media.single, reason: 'It should open on the photo tapped');
    });

    testWidgets('Should not build the article again when scrolling back to it from the replies', (tester) async {
      await openArticle(tester);
      final built = tester.element(find.byType(ArticleWidget).first);
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first).position;

      await ignoringOverflow(() async {
        scroll.jumpTo(scroll.maxScrollExtent);
        await tester.pump();
      });
      expect(find.byType(ArticleWidget), findsNothing, reason: 'The replies should have taken the whole screen');
      await ignoringOverflow(() async {
        scroll.jumpTo(0);
        await tester.pump();
      });

      expect(
        tester.element(find.byType(ArticleWidget).first),
        same(built),
        reason: 'Building a long article freezes the scroll',
      );
    });
  });
}
