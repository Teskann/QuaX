import 'package:quax/saved/stored_post.dart';
import 'package:quax/utils/content_filter.dart';

class SavedFilters {
  /// Null shows every post, with or without media.
  final PostMedia? media;
  final ContentFilter articles;

  const SavedFilters({this.media, this.articles = ContentFilter.include});

  static const none = SavedFilters();

  SavedFilters withMedia(PostMedia? media) => SavedFilters(media: media, articles: articles);

  SavedFilters withArticles(ContentFilter articles) => SavedFilters(media: media, articles: articles);

  List<SavedFilter> get active => [
    if (articles != ContentFilter.include) SavedArticlesFilter(articles),
    if (media case final media?) SavedMediaFilter(media),
  ];

  SavedFilters without(SavedFilter filter) => switch (filter) {
    SavedArticlesFilter() => withArticles(ContentFilter.include),
    SavedMediaFilter() => withMedia(null),
  };

  @override
  bool operator ==(Object other) => other is SavedFilters && other.media == media && other.articles == articles;

  @override
  int get hashCode => Object.hash(media, articles);
}

sealed class SavedFilter {
  const SavedFilter();

  bool matches(StoredPost post);
}

class SavedArticlesFilter extends SavedFilter {
  final ContentFilter articles;

  const SavedArticlesFilter(this.articles);

  @override
  bool matches(StoredPost post) => switch (articles) {
    ContentFilter.include => true,
    ContentFilter.only => post.isArticle,
    ContentFilter.exclude => !post.isArticle,
  };
}

class SavedMediaFilter extends SavedFilter {
  final PostMedia media;

  const SavedMediaFilter(this.media);

  @override
  bool matches(StoredPost post) => post.hasMedia(media);
}
