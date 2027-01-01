import 'package:material_ui/material_ui.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/user.dart';
import 'package:intl/intl.dart';
import 'package:quax/community/community.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/saved/stored_post.dart';

final DateFormat sqliteDateFormat = DateFormat('yyyy-MM-dd HH:mm:ss', 'en_US');

mixin ToMappable {
  Map<String, dynamic> toMap();
}

class SavedTweet with ToMappable, StoredPost {
  @override
  final String id;
  final String? user;
  @override
  final String? content;
  final Set<String> folderIds;
  final DateTime? savedAt;

  SavedTweet({required this.id, required this.user, required this.content, this.folderIds = const {}, this.savedAt});

  factory SavedTweet.fromMap(Map<String, Object?> map) {
    return SavedTweet(
        id: map['id'] as String,
        user: map['user_id'] as String?,
        content: map['content'] as String?,
        folderIds: switch (map) {
          {'folder_ids': List folderIds} => {...folderIds.cast<String>()},
          // Backups made when a post had a single folder
          {'folder_id': String folderId} => {folderId},
          _ => const {},
        },
        savedAt: switch (map['saved_at']) {
          // SQLite's CURRENT_TIMESTAMP is in UTC
          String savedAt => sqliteDateFormat.tryParseUtc(savedAt),
          _ => null,
        });
  }

  SavedTweet copyWith({String? id, String? user, String? content, Set<String>? folderIds}) {
    return SavedTweet(
        id: id ?? this.id,
        user: user ?? this.user,
        content: content ?? this.content,
        folderIds: folderIds ?? this.folderIds,
        savedAt: savedAt);
  }

  @override
  Map<String, dynamic> toMap() {
    final savedAt = this.savedAt;
    return {
      'id': id,
      'content': content,
      'user_id': user,
      'folder_ids': folderIds.toList(),
      if (savedAt != null) 'saved_at': sqliteDateFormat.format(savedAt.toUtc()),
    };
  }
}

class LikedTweet with ToMappable, StoredPost {
  @override
  final String id;
  final String? user;
  @override
  final String? content;
  final String? likedAt;

  LikedTweet({required this.id, required this.user, required this.content, this.likedAt});

  factory LikedTweet.fromMap(Map<String, Object?> map) {
    return LikedTweet(
        id: map['id'] as String,
        user: map['user_id'] as String?,
        content: map['content'] as String?,
        likedAt: map['liked_at'] as String?);
  }

  @override
  Map<String, dynamic> toMap() {
    return {'id': id, 'content': content, 'user_id': user, 'liked_at': ?likedAt};
  }
}

class SavedTweetFolder with ToMappable {
  final String id;
  final String name;
  final int position;
  final DateTime createdAt;

  SavedTweetFolder({required this.id, required this.name, this.position = 0, required this.createdAt});

  factory SavedTweetFolder.fromMap(Map<String, Object?> map) {
    return SavedTweetFolder(
        id: map['id'] as String,
        name: map['name'] as String,
        position: (map['position'] as int?) ?? 0,
        createdAt: DateTime.parse(map['created_at'] as String));
  }

  SavedTweetFolder copyWith({String? name, int? position}) {
    return SavedTweetFolder(
        id: id, name: name ?? this.name, position: position ?? this.position, createdAt: createdAt);
  }

  @override
  Map<String, dynamic> toMap() {
    return {'id': id, 'name': name, 'position': position, 'created_at': createdAt.toIso8601String()};
  }
}

sealed class Subscription with ToMappable {
  final String id;
  final String screenName;
  final String name;
  final String? profileImageUrlHttps;
  final bool verified;
  final DateTime createdAt;
  final bool inFeed;

  Subscription(
      {required this.id,
      required this.screenName,
      required this.name,
      required this.profileImageUrlHttps,
      required this.verified,
      required this.createdAt,
      required this.inFeed,
      });
}

/// An account or a saved search. X finds its posts with a search.
sealed class SearchableSubscription extends Subscription {
  SearchableSubscription(
      {required super.id,
      required super.screenName,
      required super.name,
      required super.profileImageUrlHttps,
      required super.verified,
      required super.createdAt,
      required super.inFeed});

  /// How X looks this subscription up in a search query.
  String get searchTerm;
}

/// A subscription stored and shown with a name and a banner, such as a community.
sealed class BannerSubscription extends Subscription {
  final String? bannerUrl;

  BannerSubscription({required super.id, required super.name, required this.bannerUrl, required super.createdAt})
      : super(screenName: name, verified: false, profileImageUrlHttps: bannerUrl, inFeed: true);

  BannerSubscription.fromMap(Map<String, Object?> map)
      : this(
            id: map['id'] as String,
            name: map['name'] as String,
            bannerUrl: map['banner_url'] as String?,
            createdAt: DateTime.parse(map['created_at'] as String));

  // Two kinds of subscription can have the same id
  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is BannerSubscription && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  Map<String, dynamic> toMap() =>
      {'id': id, 'name': name, 'banner_url': bannerUrl, 'created_at': sqliteDateFormat.format(createdAt)};
}

class CommunitySubscription extends BannerSubscription {
  CommunitySubscription({required super.id, required super.name, required super.bannerUrl, required super.createdAt});

  factory CommunitySubscription.fromCommunity(Community community) => CommunitySubscription(
      id: community.id, name: community.name, bannerUrl: community.bannerUrl, createdAt: DateTime.now());

  CommunitySubscription.fromMap(super.map) : super.fromMap();
}

class ListSubscription extends BannerSubscription {
  ListSubscription({required super.id, required super.name, required super.bannerUrl, required super.createdAt});

  factory ListSubscription.fromList(XList list) =>
      ListSubscription(id: list.id, name: list.name, bannerUrl: list.bannerUrl, createdAt: DateTime.now());

  ListSubscription.fromMap(super.map) : super.fromMap();
}

class SearchSubscription extends SearchableSubscription {
  SearchSubscription({required super.id, required super.createdAt})
      : super(name: id, screenName: id, verified: false, profileImageUrlHttps: null, inFeed: true);

  factory SearchSubscription.fromMap(Map<String, Object?> map) {
    return SearchSubscription(id: map['id'] as String, createdAt: DateTime.parse(map['created_at'] as String));
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is SearchSubscription && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String get searchTerm => '($id)';

  @override
  Map<String, dynamic> toMap() {
    // TODO: Created at date format
    return {'id': id, 'created_at': sqliteDateFormat.format(createdAt)};
  }
}

class UserSubscription extends SearchableSubscription {
  UserSubscription(
      {required super.id,
      required super.screenName,
      required super.name,
      required super.profileImageUrlHttps,
      required super.verified,
      required super.createdAt,
      required super.inFeed
      });

  factory UserSubscription.fromMap(Map<String, Object?> map) {
    var verified = map['verified'] is int;
    var createdAt = map['created_at'] == null ? DateTime.now() : DateTime.parse(map['created_at'] as String);

    return UserSubscription(
        id: map['id'] as String,
        screenName: map['screen_name'] as String,
        name: map['name'] as String,
        profileImageUrlHttps: map['profile_image_url_https'] as String?,
        verified: verified ? map['verified'] == 1 : false,
        createdAt: createdAt,
        // Missing from the backups made before v4.0.18, when every account was in the main feed
        inFeed: map['in_feed'] != 0
    );
  }

  factory UserSubscription.fromUser(UserWithExtra user) {
    return UserSubscription(
        id: user.idStr!,
        screenName: user.screenName!,
        name: user.name!,
        profileImageUrlHttps: user.profileImageUrlHttps,
        verified: user.verified ?? false,
        // Some lists, like the members of a community, send no account creation date
        createdAt: user.createdAt ?? DateTime.now(),
        inFeed: true
    );
  }

  UserSubscription copyWith({String? name, String? profileImageUrlHttps}) {
    return UserSubscription(
        id: id,
        screenName: screenName,
        name: name ?? this.name,
        profileImageUrlHttps: profileImageUrlHttps ?? this.profileImageUrlHttps,
        verified: verified,
        createdAt: createdAt,
        inFeed: inFeed);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is UserSubscription && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String get searchTerm => 'from:$screenName';

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'screen_name': screenName,
      'name': name,
      'profile_image_url_https': profileImageUrlHttps,
      'verified': verified ? 1 : 0,
      'created_at': sqliteDateFormat.format(createdAt),
      'in_feed': inFeed ? 1 : 0,
    };
  }

  UserWithExtra toUser() {
    return UserWithExtra.fromJson({
      'id_str': id,
      'screen_name': screenName,
      'name': name,
      'profile_image_url_https': profileImageUrlHttps,
      'verified': verified
    });
  }
}

class SubscriptionGroup with ToMappable {
  final String id;
  final String name;
  final String icon;
  final Color? color;
  final int numberOfMembers;
  final DateTime createdAt;
  final bool includeReplies;
  final bool includeRetweets;

  IconData get iconData => deserializeIconData(icon);

  SubscriptionGroup(
      {required this.id,
      required this.name,
      required this.icon,
      required this.color,
      required this.numberOfMembers,
      required this.createdAt,
      this.includeReplies = true,
      this.includeRetweets = true});

  factory SubscriptionGroup.fromMap(Map<String, Object?> json) {
    // This is here to handle imports of data from before v2.15.0
    var icon = json['icon'] as String?;
    if (icon == null || icon == 'rss' || icon == '') {
      icon = defaultGroupIcon;
    }

    return SubscriptionGroup(
        id: json['id'] as String,
        name: json['name'] as String,
        icon: icon,
        color: json['color'] == null ? null : Color(json['color'] as int),
        numberOfMembers: json['number_of_members'] == null ? 0 : json['number_of_members'] as int,
        createdAt: DateTime.parse(json['created_at'] as String),
        includeReplies: json['include_replies'] != 0,
        includeRetweets: json['include_retweets'] != 0);
  }

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'icon': icon,
      'color': color?.toARGB32(),
      'created_at': createdAt.toIso8601String(),
      'include_replies': includeReplies ? 1 : 0,
      'include_retweets': includeRetweets ? 1 : 0,
    };
  }
}

class SubscriptionGroupGet {
  final String id;
  final String name;
  final String icon;
  final List<Subscription> subscriptions;
  final Set<String> groupMemberIds;
  bool includeReplies;
  bool includeRetweets;
  bool includeGroupMembers;

  SubscriptionGroupGet(
      {required this.id,
      required this.name,
      required this.icon,
      required this.subscriptions,
      required this.includeReplies,
      required this.includeRetweets,
      this.includeGroupMembers = true,
      this.groupMemberIds = const {}});

  bool get isMainFeed => id == '-1';

  Iterable<Subscription> get feedSubscriptions => isMainFeed
      ? subscriptions.where((s) => s.inFeed && (includeGroupMembers || !groupMemberIds.contains(s.id)))
      : subscriptions;
}

class SubscriptionGroupMember with ToMappable {
  final String group;
  final String profile;

  /// The name of the kind of subscription, empty in the backups of older versions.
  final String kind;

  SubscriptionGroupMember({required this.group, required this.profile, required this.kind});

  factory SubscriptionGroupMember.fromMap(Map<String, Object?> json) => SubscriptionGroupMember(
      group: json['group_id'] as String, profile: json['profile_id'] as String, kind: json['kind'] as String? ?? '');

  SubscriptionGroupMember withKind(String kind) => SubscriptionGroupMember(group: group, profile: profile, kind: kind);

  @override
  Map<String, dynamic> toMap() {
    return {'group_id': group, 'profile_id': profile, 'kind': kind};
  }
}

class Account with ToMappable {
  final String id;
  final dynamic authHeader;
  final String? screenName;
  final String? name;
  final String? pictureUrl;

  /// The id of the account on X, which stays the same from one login to the next. Unknown for those saved before.
  final String? userId;

  Account(
      {required this.id,
      required this.authHeader,
      required this.screenName,
      this.name,
      this.pictureUrl,
      this.userId});

  factory Account.fromMap(Map<String, Object?> map) {
    return Account(
        id: map['id'] as String,
        authHeader: map['auth_header'],
        screenName: map['screen_name'] as String?,
        name: map['name'] as String?,
        pictureUrl: map['picture_url'] as String?,
        userId: map['user_id'] as String?);
  }

  Account withProfile({String? screenName, String? name, String? pictureUrl}) => Account(
      id: id,
      authHeader: authHeader,
      screenName: screenName ?? this.screenName,
      name: name,
      pictureUrl: pictureUrl,
      userId: userId);

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Account && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'auth_header': authHeader,
      'screen_name': screenName,
      'name': name,
      'picture_url': pictureUrl,
      'user_id': userId,
    };
  }
}
