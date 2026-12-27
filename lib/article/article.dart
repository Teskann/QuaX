import 'package:dart_twitter_api/twitter_api.dart' show Media;
import 'package:quax/article/article_parser.dart';

class Article {
  final String title;
  final String previewText;
  final List<ArticleTextBlock> textParts;
  final Map<int, EntityValue> entities;
  final Media? cover;

  late final _entitiesInReadingOrder = [
    for (final part in textParts)
      for (final range in part.entityRanges) ?entities[range['key']],
  ];

  /// Every photo and video, to go through them full screen.
  late final List<Media> media = [
    ?cover,
    ..._entitiesInReadingOrder.whereType<ArticleMediaEntity>().expand((entity) => entity.media),
  ];

  late final List<String> embeddedPostIds = _entitiesInReadingOrder
      .whereType<TweetEntity>()
      .map((entity) => entity.id)
      .toList();

  Article(this.title, this.previewText, this.textParts, this.entities, this.cover);

  Map<String, dynamic> toJson() => {'title': title, 'previewText': previewText, 'coverMediaUrl': cover?.mediaUrlHttps};

  factory Article.fromJson(Map<String, dynamic> e) => Article(
    e['title'] as String? ?? '',
    e['previewText'] as String? ?? '',
    [],
    {},
    savedCover(e['coverMediaUrl'] as String?),
  );

  factory Article.fromGraphqlJson(Map<String, dynamic> articleResult) {
    final content = articleResult['content_state'] as Map<String, dynamic>?;
    return Article(
      articleResult['title'] as String? ?? '',
      articleResult['preview_text'] as String? ?? '',
      (content?['blocks'] as List<dynamic>? ?? []).map((block) => blockToRichText(block)).toList(),
      EntityMapParser.parse(content?['entityMap'], articleResult['media_entities'] as List<dynamic>? ?? const []),
      parseArticleMedia(articleResult['cover_media'] as Map<String, dynamic>?),
    );
  }
}
