import 'package:dart_twitter_api/twitter_api.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/utils/link_gesture_recognizer.dart';

abstract class Entity {
  List<int>? indices;
  
  Entity(this.indices);
  
  InlineSpan getContent();
  
  int getEntityStart() {
    return indices![0];
  }
  
  int getEntityEnd() {
    return indices![1];
  }
}

class HashtagEntity extends Entity {
  final Hashtag hashtag;
  final Function onTap;

  HashtagEntity(this.hashtag, this.onTap) : super(hashtag.indices);

  @override
  InlineSpan getContent() {
    return TextSpan(
        text: '#${hashtag.text}',
        recognizer: TapGestureRecognizer()
          ..onTap = () {
            onTap();
          });
  }
}

class UserMentionEntity extends Entity {
  final UserMention mention;
  final Function onTap;

  UserMentionEntity(this.mention, this.onTap) : super(mention.indices);

  @override
  InlineSpan getContent() {
    return TextSpan(
        text: '@${mention.screenName}',
        recognizer: TapGestureRecognizer()
          ..onTap = () {
            onTap();
          });
  }
}

class UrlEntity extends Entity {
  final Url url;
  final String? text;
  final Function onTap;
  final VoidCallback? onLongPress;

  UrlEntity(this.url, this.onTap, this.onLongPress, {required this.text}) : super(url.indices);

  @override
  InlineSpan getContent() {
    return TextSpan(
        text: text,
        recognizer: LinkGestureRecognizer()
          ..onTap = () {
            onTap();
          }
          ..onLongPress = onLongPress);
  }
}

class HiddenUrlEntity extends Entity {
  HiddenUrlEntity(Url url) : super(url.indices);

  @override
  InlineSpan getContent() {
    return const TextSpan(text: "");
  }
}

class MediaEntity extends Entity {
  final Media media;

  MediaEntity(this.media) : super(media.indices);

  @override
  InlineSpan getContent() {
    return TextSpan(text: "");
  }
}