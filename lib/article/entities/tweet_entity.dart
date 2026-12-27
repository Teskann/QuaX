part of 'entity_value.dart';

/// A post embedded in an article. X only gives its [id].
class TweetEntity extends EntityValue {
  final String id;

  const TweetEntity(this.id);
}
