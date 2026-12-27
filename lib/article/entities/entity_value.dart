import 'package:dart_twitter_api/twitter_api.dart';

part 'markdown_entity.dart';
part 'media_entity.dart';
part 'tweet_entity.dart';
part 'link_entity.dart';
part 'divider_entity.dart';

sealed class EntityValue {
  const EntityValue();
}
