import 'package:quax/utils/urls.dart';

class Community {
  final String id;
  final String name;
  final String? description;
  final int memberCount;
  final String? bannerUrl;
  final String? topic;
  final DateTime? createdAt;
  final List<String> rules;
  final List<String> memberAvatarUrls;

  const Community({
    required this.id,
    required this.name,
    this.description,
    this.memberCount = 0,
    this.bannerUrl,
    this.topic,
    this.createdAt,
    this.rules = const [],
    this.memberAvatarUrls = const [],
  });

  /// Reads a CommunityQuery body; null when X sent no community.
  static Community? fromGraphql(Map<String, dynamic> body) => fromResult(body['data']?['communityResults']?['result']);

  static Community? fromResult(dynamic result) {
    if (result is! Map<String, dynamic> || result['__typename'] != 'Community') return null;

    final id = result['rest_id'] as String? ?? result['id_str'] as String?;
    if (id == null) return null;

    final createdAt = result['created_at'] as int?;
    return Community(
      id: id,
      name: result['name'] as String? ?? '',
      description: result['description'] as String?,
      memberCount: result['member_count'] as int? ?? 0,
      bannerUrl: _bannerUrl(result),
      topic: result['primary_community_topic']?['topic_name'] as String?,
      createdAt: createdAt == null ? null : DateTime.fromMillisecondsSinceEpoch(createdAt),
      rules: _strings(result['rules'], (rule) => rule['name']),
      memberAvatarUrls: _strings(result['members_facepile_results'], (m) => m['result']?['avatar']?['image_url']),
    );
  }

  /// Reads the card of a post that shares a community; null when the card does not link to one.
  static Community? fromUnifiedCard(Map<String, dynamic> unifiedCard) {
    final details = unifiedCard['component_objects']?['details_1']?['data'];
    if (details is! Map<String, dynamic>) return null;

    final id = _cardCommunityId(unifiedCard, details['destination']);
    if (id == null) return null;

    final name = _mapAt(details, 'name')?['content'];
    final memberCount = details['member_count'];
    return Community(
      id: id,
      name: name is String ? name : '',
      memberCount: memberCount is num ? memberCount.toInt() : 0,
      bannerUrl: _cardBannerUrl(unifiedCard),
      memberAvatarUrls: _cardMemberAvatarUrls(details['members_facepile'], unifiedCard['users']),
    );
  }

  static String? _cardCommunityId(Map<String, dynamic> unifiedCard, dynamic destination) {
    final link = _mapAt(unifiedCard['destination_objects'], destination)?['data']?['url_data']?['url'];
    final uri = link is String ? Uri.tryParse(link) : null;
    return uri == null ? null : parseCommunityLink(uri)?.id;
  }

  static String? _cardBannerUrl(Map<String, dynamic> unifiedCard) {
    final mediaId = _mapAt(unifiedCard['component_objects'], 'media_1')?['data']?['id'];
    final banner = _mapAt(unifiedCard['media_entities'], mediaId)?['media_url_https'];
    return banner is String ? banner : null;
  }

  static List<String> _cardMemberAvatarUrls(dynamic facepileIds, dynamic usersById) =>
      (facepileIds is List ? facepileIds : const [])
          .map((id) => _mapAt(usersById, '$id')?['profile_image_url_https'])
          .whereType<String>()
          .toList(growable: false);

  static Map<dynamic, dynamic>? _mapAt(dynamic map, dynamic key) {
    final value = map is Map ? map[key] : null;
    return value is Map ? value : null;
  }

  static String? _bannerUrl(Map<String, dynamic> result) =>
      (result['custom_banner_media'] ?? result['default_banner_media'])?['media_info']?['original_img_url'] as String?;

  static List<String> _strings(dynamic list, dynamic Function(Map<String, dynamic>) read) => (list is List ? list : const [])
      .whereType<Map<String, dynamic>>()
      .map(read)
      .whereType<String>()
      .toList(growable: false);
}
