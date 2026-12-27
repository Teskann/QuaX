part of 'entity_value.dart';

/// Photos and videos shown together, with an optional caption.
class ArticleMediaEntity extends EntityValue {
  final List<Media> media;
  final String? caption;

  const ArticleMediaEntity(this.media, {this.caption});
}
