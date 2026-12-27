import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:quax/article/article_text_block.dart';
import 'package:quax/tweet/tweet_card_style.dart';

ArticleTextBlock blockToRichText(Map<String, dynamic> block) {
  final entityRanges = block['entityRanges'] as List<dynamic>? ?? const [];
  final (type, style) = switch (block['type']) {
    'atomic' => (ArticleTextBlockType.atomic, articleTextStyle),
    'unordered-list-item' => (ArticleTextBlockType.unorderedListItem, articleTextStyle),
    'ordered-list-item' => (ArticleTextBlockType.orderedListItem, articleTextStyle),
    'blockquote' => (ArticleTextBlockType.blockquote, articleTextStyle),
    'header-one' => (ArticleTextBlockType.header, _headerStyle(24)),
    'header-two' => (ArticleTextBlockType.header, _headerStyle(22)),
    'header-three' => (ArticleTextBlockType.header, _headerStyle(20)),
    _ => (ArticleTextBlockType.unstyled, articleTextStyle),
  };
  return ArticleTextBlock(TextSpan(style: style, children: _styledSpans(block, style)), entityRanges, type);
}

/// As large as the text of an opened post.
const articleTextStyle = TextStyle(fontSize: largePostTextSize, height: 1.6);

TextStyle _headerStyle(double size) =>
    TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -0.2);

/// Cuts the text of [block] wherever a style, an entity, a link or a mention starts or ends.
List<TextSpan> _styledSpans(Map<String, dynamic> block, TextStyle baseStyle) {
  final text = block['text'] as String? ?? '';
  if (text.isEmpty) return [TextSpan(text: '', style: baseStyle)];

  final styles = _markersOf<String>(text, block['inlineStyleRanges'], 'style');
  final entities = _markersOf<int>(text, block['entityRanges'], 'key');
  final urls = _markersOf<String>(text, block['data']?['urls'], 'text');
  final mentions = _markersOf<String>(text, block['data']?['mentions'], 'text');
  final breaks = [...styles, ...entities, ...urls, ...mentions].expand((marker) => [marker.start, marker.end]);

  final spans = <TextSpan>[];
  var current = 0;
  while (current < text.length) {
    final end = breaks.where((position) => position > current).fold(text.length, min);
    spans.add(_segmentSpan(
      text.substring(current, end),
      styles.at(current).fold(baseStyle, _applyInlineStyle),
      entityKey: entities.at(current).firstOrNull,
      url: urls.at(current).firstOrNull,
      screenName: mentions.at(current).firstOrNull,
    ));
    current = end;
  }
  return spans;
}

TextSpan _segmentSpan(String text, TextStyle style, {int? entityKey, String? url, String? screenName}) {
  if (entityKey != null) return EntityPlaceHolderTextSpan(entityText: text, entityKey: entityKey, style: style);
  if (url != null) return DataUrlTextSpan(text: text, url: url, style: style);
  if (screenName != null) return DataMentionTextSpan(text: text, screenName: screenName, style: style);
  return TextSpan(text: text, style: style);
}

// Converts a Unicode code point offset to a Dart UTF-16 code unit offset.
// Necessary because the API provides code point offsets, but Dart's String
// is UTF-16 where emojis (and other non-BMP characters) occupy 2 code units.
int _cpToUtf16(String text, int cpOffset) {
  int utf16 = 0;
  int cp = 0;
  for (final rune in text.runes) {
    if (cp == cpOffset) break;
    utf16 += rune > 0xFFFF ? 2 : 1;
    cp++;
  }
  return utf16;
}

/// A part of a text and what X says of it: a style, the key of an entity, a link or a mention.
typedef _Marker<T> = ({int start, int end, T value});

extension<T> on List<_Marker<T>> {
  Iterable<T> at(int position) =>
      where((marker) => position >= marker.start && position < marker.end).map((marker) => marker.value);
}

List<_Marker<T>> _markersOf<T>(String text, List<dynamic>? ranges, String valueKey) {
  final markers = <_Marker<T>>[];
  for (final range in (ranges ?? const []).whereType<Map<String, dynamic>>()) {
    // Styles and entities give an offset and a length, links and mentions two indexes
    final from = (range['offset'] ?? range['fromIndex'] ?? 0) as int;
    final to = (range['toIndex'] ?? from + (range['length'] ?? 0)) as int;
    final start = _cpToUtf16(text, from);
    final end = _cpToUtf16(text, to);
    final value = range[valueKey];
    if (start < end && value is T) markers.add((start: start, end: end, value: value));
  }
  return markers;
}

TextStyle _applyInlineStyle(TextStyle style, String styleName) {
  switch (styleName.toLowerCase()) {
    case 'bold':
      return style.copyWith(fontWeight: FontWeight.bold);
    case 'italic':
      return style.copyWith(fontStyle: FontStyle.italic);
    case 'underline':
      return style.copyWith(decoration: TextDecoration.underline);
    case 'strikethrough':
      return style.copyWith(decoration: TextDecoration.lineThrough);
    default:
      return style;
  }
}
