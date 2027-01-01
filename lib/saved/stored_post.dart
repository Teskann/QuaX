import 'dart:convert';

import 'package:html_unescape/html_unescape.dart';
import 'package:quax/client/client.dart';

enum PostMedia {
  images('photo'),
  videos('video'),
  gifs('animated_gif');

  const PostMedia(this.type);

  /// How X names it.
  final String type;
}

/// A post kept in the database: saved or liked.
mixin StoredPost {
  String get id;

  /// Null when the post was too big to be read.
  String? get content;

  late final _SearchableContent _searchable = _SearchableContent.of(content);

  bool hasMedia(PostMedia media) => _searchable.media.contains(media);

  bool get isArticle => _searchable.isArticle;

  /// [words] are in lower case.
  bool hasEveryWord(Iterable<String> words) => words.every(_searchable.text.contains);
}

/// The user never sees these, only the addresses they lead to.
final _shortLink = RegExp(r'https://t\.co/\w+');

class _SearchableContent {
  /// In lower case.
  final String text;
  final Set<PostMedia> media;
  final bool isArticle;

  const _SearchableContent(this.text, this.media, {required this.isArticle});

  factory _SearchableContent.of(String? content) {
    final stored = _decode(content);
    if (stored == null) return const _SearchableContent('', {}, isArticle: false);

    final post = stored.retweetedStatusWithCard ?? stored;
    final types = post.extendedEntities?.media?.map((media) => media.type).toSet() ?? const {};
    return _SearchableContent(
      [post, ?post.quotedStatusWithCard].expand(_textsOf).nonNulls.join('\n').toLowerCase(),
      PostMedia.values.where((media) => types.contains(media.type)).toSet(),
      isArticle: post.article != null,
    );
  }

  /// Null for a post that cannot be read, which must not break the search of the others.
  static TweetWithCard? _decode(String? content) {
    if (content == null) return null;
    try {
      return TweetWithCard.fromJson(jsonDecode(content));
    } catch (_) {
      return null;
    }
  }

  static List<String?> _textsOf(TweetWithCard post) => [
    post.user?.name,
    '@${post.user?.screenName ?? ''}',
    HtmlUnescape().convert(post.noteText ?? post.fullText ?? post.text ?? '').replaceAll(_shortLink, ''),
    ...?(post.noteEntities ?? post.entities)?.urls?.map((url) => url.expandedUrl),
    post.article?.title,
  ];
}
