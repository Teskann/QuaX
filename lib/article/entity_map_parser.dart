import 'dart:convert';

import 'package:dart_twitter_api/twitter_api.dart';

import 'package:quax/article/article_entities.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/utils/iterables.dart';

class EntityMapParser {
  static Map<int, EntityValue> parse(dynamic json, List<dynamic> mediaEntitiesJson) {
    final List<dynamic> entityList;

    if (json is String) {
      final decoded = jsonDecode(json);
      if (decoded is Map<String, dynamic>) {
        entityList = (decoded['entityMap'] as List<dynamic>? ?? <dynamic>[]);
      } else if (decoded is List<dynamic>) {
        entityList = decoded;
      } else {
        return <int, EntityValue>{};
      }
    } else if (json is Map<String, dynamic>) {
      entityList = (json['entityMap'] as List<dynamic>? ?? <dynamic>[]);
    } else if (json is List<dynamic>) {
      entityList = json;
    } else {
      return <int, EntityValue>{};
    }

    final result = <int, EntityValue>{};

    for (final item in entityList) {
      if (item is! Map<String, dynamic>) continue;

      final keyRaw = item['key'];
      final key = int.tryParse('$keyRaw');
      if (key == null) continue;

      final value = item['value'];
      if (value is! Map<String, dynamic>) continue;

      final type = (value['type'] ?? '').toString();
      final data = value['data'];

      if (data is! Map<String, dynamic>) continue;

      switch (type) {
        case 'MARKDOWN':
          final markdown = data['markdown']?.toString();
          if (markdown != null) {
            result[key] = MarkdownEntity(markdown: markdown);
          }
          break;

        case 'MEDIA':
          final media = _mediaOf(data, mediaEntitiesJson);
          if (media.isNotEmpty) result[key] = ArticleMediaEntity(media, caption: data['caption'] as String?);
          break;

        case 'TWEET':
          final id = data['tweetId']?.toString();
          if (id != null) result[key] = TweetEntity(id);
          break;

        case 'LINK':
          final url = data['url']?.toString();
          if (url != null) {
            result[key] = LinkEntity(url: url);
          }
          break;

        case 'DIVIDER':
          result[key] = const DividerEntity();
      }
    }

    return result;
  }

  static List<Media> _mediaOf(Map<String, dynamic> data, List<dynamic> mediaEntitiesJson) {
    final items = data['mediaItems'];
    if (items is! List) return const [];
    return items
        .map((item) => mediaEntitiesJson.firstWhereOrNull((media) => media['media_id'] == item['mediaId']))
        .map((media) => parseArticleMedia(media as Map<String, dynamic>?))
        .nonNulls
        .toList();
  }
}

/// Reads a photo or a video of an article the way those of a post are.
Media? parseArticleMedia(Map<String, dynamic>? entity) {
  final info = entity?['media_info'] as Map<String, dynamic>?;
  final variants = info?['variants'] as List<dynamic>?;
  final picture = variants == null ? info : info?['preview_image'] as Map<String, dynamic>?;
  final url = picture?['original_img_url'] as String?;
  if (url == null) return null;

  final media = createMediaFromUrl(url)
    ..idStr = entity?['media_id'] as String?
    ..sizes = _sizeOf(picture?['original_img_width'] as int? ?? 1, picture?['original_img_height'] as int? ?? 1);
  if (variants == null) return media;

  final ratio = info?['aspect_ratio'] as Map<String, dynamic>?;
  return media
    ..type = 'video'
    ..videoInfo = (VideoInfo()
      ..aspectRatio = [ratio?['numerator'] as int? ?? 1, ratio?['denominator'] as int? ?? 1]
      ..durationMillis = info?['duration_millis'] as int?
      ..variants = [
        for (final variant in variants)
          Variant()
            ..bitrate = variant['bit_rate'] as int?
            ..contentType = variant['content_type'] as String?
            ..url = variant['url'] as String?,
      ]);
}

/// The cover of a saved article. Its size is not saved: most covers are 5:2.
Media? savedCover(String? url) => url == null ? null : (createMediaFromUrl(url)..sizes = _sizeOf(5, 2));

Sizes _sizeOf(int width, int height) => Sizes()
  ..large = (Size()
    ..w = width
    ..h = height);
