import 'dart:async';
import 'dart:convert';

// ignore: implementation_imports - convertTwitterDateTime is not exported by twitter_api.dart
import 'package:dart_twitter_api/src/utils/date_utils.dart';
import 'package:dart_twitter_api/twitter_api.dart';
import 'package:ffcache/ffcache.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_selector.dart';
import 'package:quax/client/account_status.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client_regular_account.dart';
import 'package:quax/client/client_unauthenticated.dart';
import 'package:quax/client/rate_limit_tracker.dart';
import 'package:quax/community/community.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/profile/profile_model.dart';
import 'package:quax/space/space.dart';
import 'package:quax/article/article.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/cache.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/paging.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

const Duration _defaultTimeout = Duration(seconds: 30);

class _QuackerTwitterClient extends TwitterClient {
  static final log = Logger('_QuackerTwitterClient');

  _QuackerTwitterClient() : super(consumerKey: '', consumerSecret: '', token: '', secret: '');

  @override
  Future<http.Response> get(Uri uri, {Map<String, String>? headers, Duration? timeout}) =>
      _withCheckedResponseStatusCode(fetch(uri, headers: headers), timeout: timeout);

  static Future<http.Response> _withCheckedResponseStatusCode(Future<http.Response> request, {Duration? timeout}) {
    return request.timeout(timeout ?? _defaultTimeout).then((response) {
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      } else if (response.statusCode == 404) {
        return Future.error(NotFoundException());
      } else {
        return Future.error(HttpException(response));
      }
    });
  }

  /// Tries accounts with a credit left on the endpoint, retrying on another
  /// account when one returns a 429 (rate-limited for that endpoint, tracked in
  /// memory). Rate limits are per-endpoint, so a 429 on one endpoint never
  /// blocks another. Any other error is surfaced as-is.
  ///
  /// [RateLimitedException] is thrown when every account is out of credits or
  /// got a 429, without sending a request once the known credits are spent.
  /// With no account, an unauthenticated (guest) request is sent, and
  /// [NoAccountAvailableException] is thrown only if it also fails.
  static Future<http.Response> fetch(Uri uri, {Map<String, String>? headers}) async {
    if (mockXServer.isNotEmpty) {
      return http.get(Uri.parse('$mockXServer/${uri.host}${uri.path}').replace(query: uri.hasQuery ? uri.query : null));
    }
    final endpoint = uri.path;
    final now = DateTime.now();
    final accounts = await getAccounts();
    final selector = AccountSelector(accounts,
        hasCredit: (a) => RateLimitTracker.hasCredit(AccountEndpoint(accountId: a.id, endpoint: endpoint), now));
    final tried = <String>{};

    while (true) {
      final account = selector.pick(exclude: tried);
      if (account == null) {
        break;
      }
      tried.add(account.id);
      final accountEndpoint = AccountEndpoint(accountId: account.id, endpoint: endpoint);
      RateLimitTracker.consume(accountEndpoint, now);

      final response = await XRegularAccount()
          .fetch(uri, headers: headers, log: log, authHeader: json.decode(account.authHeader));
      _recordQuota(accountEndpoint, response);
      if (response.statusCode == 401) {
        AccountStatusTracker.recordRefusal(accountEndpoint, AccountStatus.sessionExpired);
        throw SessionRejectedException(account.screenName);
      }
      final answer = HttpException(response);
      if (isSuspension(answer)) {
        AccountStatusTracker.recordRefusal(accountEndpoint, AccountStatus.suspended);
        throw AccountSuspendedException(account, answer);
      }
      if (response.statusCode == 200) {
        AccountStatusTracker.recordAnswer(accountEndpoint);
      }
      if (response.statusCode != 429) {
        return response;
      }
    }

    if (accounts.isEmpty) {
      // No account at all: still attempt an unauthenticated (guest) request so we
      // never error before sending one. Only invite to add an account if it fails.
      final guest = await fetchUnauthenticated(uri, headers: headers, log: log);
      if (guest.statusCode >= 200 && guest.statusCode < 300) {
        return guest;
      }
      throw NoAccountAvailableException();
    }
    // every account was out of credits or rate-limited on this endpoint
    throw RateLimitedException(_earliestReset(accounts, endpoint));
  }

  static void _recordQuota(AccountEndpoint accountEndpoint, http.Response response) {
    final limit = RateLimit.fromHeaders(response.headers);
    if (response.statusCode == 429) {
      final resetAt = limit?.resetAt ?? DateTime.now().add(rateLimitFallback);
      RateLimitTracker.record(accountEndpoint, RateLimit(0, resetAt));
    } else if (limit != null) {
      RateLimitTracker.record(accountEndpoint, limit);
    }
  }

  static DateTime? _earliestReset(List<Account> accounts, String endpoint) {
    final now = DateTime.now();
    return accounts
        .map((a) => RateLimitTracker.of(AccountEndpoint(accountId: a.id, endpoint: endpoint), now)?.resetAt)
        .nonNulls
        .sorted((a, b) => a.compareTo(b))
        .firstOrNull;
  }
}

class UnknownProfileResultType with SyntheticException implements Exception {
  final String type;
  final String message;
  final String uri;

  UnknownProfileResultType(this.type, this.message, this.uri);

  @override
  String toString() {
    return 'Unknown profile result type: {type: $type, message: $message, uri: $uri}';
  }
}

class UnknownProfileUnavailableReason with SyntheticException implements Exception {
  final String reason;
  final String uri;

  UnknownProfileUnavailableReason(this.reason, this.uri);

  @override
  String toString() {
    return 'Unknown profile unavailable reason: {reason: $reason, uri: $uri}';
  }
}

class Twitter {
  static TwitterApi _twitterApi = TwitterApi(client: _QuackerTwitterClient());

  @visibleForTesting
  static set client(AbstractTwitterClient client) => _twitterApi = TwitterApi(client: client);

  static final FFCache _cache = FFCache();

  static Map<String, String> defaultParams = {
    'include_profile_interstitial_type': '1',
    'include_blocking': '1',
    'include_blocked_by': '1',
    'include_followed_by': '1',
    'include_mute_edge': '1',
    'include_can_dm': '1',
    'include_can_media_tag': '1',
    'include_ext_has_nft_avatar': '1',
    'include_ext_is_blue_verified': '1',
    'skip_status': '1',
    'cards_platform': 'Web-12',
    'include_cards': '1',
    'include_ext_alt_text': 'true',
    'include_ext_limited_action_results': 'false',
    'include_quote_count': 'true',
    'include_reply_count': '1',
    'tweet_mode': 'extended',
    'include_ext_collab_control': 'true',
    'include_entities': 'true',
    'include_user_entities': 'true',
    'include_ext_media_color': 'true',
    'include_ext_media_availability': 'true',
    'include_ext_sensitive_media_warning': 'true',
    'include_ext_trusted_friends_metadata': 'true',
    'send_error_codes': 'true',
    'simple_quoted_tweet': 'true',
    'pc': '1',
    'spelling_corrections': '1',
    'include_ext_edit_control': 'true',
    'ext':
        'mediaStats,highlightedLabel,hasNftAvatar,voiceInfo,enrichments,superFollowMetadata,unmentionInfo,editControl,collab_control,vibe,',
  };


  static const Map<String, bool> _timelineFeatures = {
    "articles_preview_enabled": true,
    "c9s_tweet_anatomy_moderator_badge_enabled": true,
    "communities_web_enable_tweet_community_results_fetch": true,
    "content_disclosure_ai_generated_indicator_enabled": true,
    "content_disclosure_indicator_enabled": true,
    "creator_subscriptions_tweet_preview_api_enabled": true,
    "freedom_of_speech_not_reach_fetch_enabled": true,
    "graphql_is_translatable_rweb_tweet_is_translatable_enabled": true,
    "longform_notetweets_consumption_enabled": true,
    "longform_notetweets_inline_media_enabled": false,
    "longform_notetweets_rich_text_read_enabled": true,
    "post_ctas_fetch_enabled": true,
    "premium_content_api_read_enabled": false,
    "profile_label_improvements_pcf_label_in_post_enabled": true,
    "responsive_web_edit_tweet_api_enabled": true,
    "responsive_web_enhance_cards_enabled": false,
    "responsive_web_graphql_timeline_navigation_enabled": true,
    "responsive_web_grok_analysis_button_from_backend": true,
    "responsive_web_grok_analyze_button_fetch_trends_enabled": false,
    "responsive_web_grok_analyze_post_followups_enabled": true,
    "responsive_web_grok_annotations_enabled": true,
    "responsive_web_grok_community_note_auto_translation_is_enabled": true,
    "responsive_web_grok_image_annotation_enabled": true,
    "responsive_web_grok_imagine_annotation_enabled": true,
    "responsive_web_grok_share_attachment_enabled": true,
    "responsive_web_grok_show_grok_translated_post": true,
    "responsive_web_jetfuel_frame": true,
    "responsive_web_jetfuel_supplementary_frame_enabled": false,
    "responsive_web_made_on_x_label_enabled": false,
    "responsive_web_nested_quote_preview_enabled": true,
    "responsive_web_profile_redirect_enabled": true,
    "responsive_web_twitter_article_tweet_consumption_enabled": true,
    "rweb_cashtags_composer_attachment_enabled": true,
    "rweb_cashtags_enabled": true,
    "rweb_conversational_replies_downvote_enabled": false,
    "rweb_tipjar_consumption_enabled": false,
    "rweb_sports_post_context_enabled": false,
    "rweb_video_screen_enabled": false,
    "standardized_nudges_misinfo": true,
    "tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled": true,
    "verified_phone_label_enabled": false,
    "view_counts_everywhere_api_enabled": true,
    "x_elections_post_context_enabled": true,
  };

  static const Map<String, bool> _profileFeatures = {
    "creator_subscriptions_tweet_preview_api_enabled": true,
    "hidden_profile_subscriptions_enabled": true,
    "highlights_tweets_tab_ui_enabled": true,
    "profile_label_improvements_pcf_label_in_post_enabled": true,
    "responsive_web_graphql_timeline_navigation_enabled": true,
    "responsive_web_profile_redirect_enabled": true,
    "responsive_web_twitter_article_notes_tab_enabled": true,
    "rweb_tipjar_consumption_enabled": false,
    "subscriptions_feature_can_gift_premium": false,
    "subscriptions_verification_info_is_identity_verified_enabled": true,
    "subscriptions_verification_info_verified_since_enabled": true,
    "verified_phone_label_enabled": false,
  };

  static Future<Profile> getProfileById(String id) => _getProfile(_userByRestIdUri(id));

  /// Asks with the auth header of an account not saved yet, while it logs in: the other requests only use saved
  /// accounts.
  static Future<Profile> getProfileByIdWithAuthHeader(String id, Map<String, String> authHeader) => _getProfile(
    _userByRestIdUri(id),
    send: (uri) => _QuackerTwitterClient._withCheckedResponseStatusCode(
      XRegularAccount().fetch(uri, log: XRegularAccount.log, authHeader: authHeader),
    ),
  );

  static Uri _userByRestIdUri(String id) =>
      Uri.https('twitter.com', '/i/api/graphql/Qs44y3K0SXxItjNi6mUFQA/UserByRestId', {
        'variables': jsonEncode({
          'userId': id,
          'withHighlightedLabel': true,
          'withSafetyModeUserFields': true,
          'withSuperFollowsUserFields': true,
        }),
        'features': jsonEncode(_profileFeatures),
      });

  static Future<Profile> getProfileByScreenName(String screenName) async {
    if (screenName.startsWith('@')) {
      screenName = screenName.substring(1);
    }
    var uri = Uri.https('x.com', '/i/api/graphql/AMIBMjtxEEATh4z8V9GtRg/UserByScreenName', {
      'variables': jsonEncode({'screen_name': screenName.toLowerCase(), "withGrokTranslatedBio": true}),
      'features': jsonEncode(_profileFeatures),
      'fieldToggles': jsonEncode({"withPayments": false, "withAuxiliaryUserLabels": true}),
    });

    return _getProfile(uri);
  }

  static Future<Profile> _getProfile(Uri uri, {Future<http.Response> Function(Uri uri)? send}) async {
    var response = await (send ?? _twitterApi.client.get)(uri);
    return parseProfile(jsonDecode(response.body) as Map<String, dynamic>, uri.toString());
  }

  /// Reads a UserByScreenName or UserByRestId body. Separate from the request so
  /// a recorded response can be replayed through the very same code.
  static Profile parseProfile(Map<String, dynamic> content, String uri) {
    var hasErrors = content.containsKey('errors');
    if (hasErrors && content['errors'] != null) {
      var errors = List.from(content['errors']);
      if (errors.isEmpty) {
        throw TwitterError(code: 0, message: 'Unknown error', uri: uri);
      } else {
        throw TwitterError(code: errors.first['code'], message: errors.first['message'], uri: uri);
      }
    }

    var result = content['data']?['user']?['result'];
    if (result == null) {
      throw TwitterError(uri: uri, code: 50, message: L10n.current.user_not_found);
    }

    var resultType = result['__typename'];
    if (resultType != null) {
      switch (resultType) {
        case 'UserUnavailable':
          var code = result['reason'];
          if (code == 'Suspended') {
            throw TwitterError(code: 63, message: result['reason'], uri: uri);
          } else {
            throw TwitterError(code: -1, message: result['reason'], uri: uri);
          }
        case 'User':
          // This means everything's fine
          break;
        default:
          break;
      }
    }

    var user = UserWithExtra.fromNonLegacyJson(result);

    return Profile(user, UserWithExtra.pinnedTweetIdsOf(result), postsHidden: UserWithExtra.postsHiddenOf(result));
  }

  // GraphQL "Following"
  static Future<PaginatedUsers> friendsList(String userId, int count, {String? cursor}) => _graphqlFollows(
        userId,
        count,
        cursor: cursor,
        queryId: '28TzLNUpOoduwH1w8n3vlw',
        operation: 'Following',
      );

  // GraphQL "Followers"
  static Future<PaginatedUsers> followersList(String userId, int count, {String? cursor}) => _graphqlFollows(
        userId,
        count,
        cursor: cursor,
        queryId: 'RE3xM4v1QcKYtlhEEcEuig',
        operation: 'Followers',
      );

  // Shared cursor-paginated GraphQL user-list fetch (Following / Followers share
  // the same timeline shape; only the query id, operation and feature flags differ).
  static Future<PaginatedUsers> _graphqlFollows(
    String userId,
    int count, {
    String? cursor,
    required String queryId,
    required String operation,
  }) async {
    final uri = Uri.https('x.com', '/i/api/graphql/$queryId/$operation', {
      "variables": jsonEncode({
        "userId": userId,
        "count": count,
        "cursor": ?cursor,
        "includePromotedContent": false,
        "withGrokTranslatedBio": true,
      }),
      "features": jsonEncode(_timelineFeatures),
    });

    return _twitterApi.client
        .get(uri)
        .then((response) => parseFollows(jsonDecode(response.body) as Map<String, dynamic>));
  }

  /// Reads a Following or Followers body; both share the timeline shape.
  static PaginatedUsers parseFollows(Map<String, dynamic> body) {
    var users = PaginatedUsers()..users = [];
    dynamic instructions =
        body["data"]?["user"]?["result"]?["timeline"]?["timeline"]?["instructions"];
    for (final instruction in instructions ?? const []) {
        if (instruction["type"] != "TimelineAddEntries" || instruction["entries"] == null) continue;
        var entries = List.from(instruction["entries"]);
        users.nextCursorStr = getCursor(entries, [], 'cursor-bottom', 'Bottom');
        users.previousCursorStr = getCursor(entries, [], 'cursor-top', 'Top');
        for (final entry in entries) {
          final userResult = entry["content"]?["itemContent"]?["user_results"]?["result"];
          if (userResult == null) continue;
          var user = UserWithExtra()
            ..screenName = userResult["core"]?["screen_name"]
            ..name = userResult["core"]?["name"]
            ..profileImageUrlHttps = userResult["avatar"]?["image_url"]
            ..verified = userResult["is_blue_verified"]
            ..createdAt = convertTwitterDateTime(userResult["core"]?["created_at"])
            ..idStr = userResult["rest_id"];
          users.users!.add(user);
      }
    }
    return users;
  }



  static Future<Follows> getProfileFollows(
    String userId,
    String type, {
    String? cursor,
    int count = 200,
  }) async {
    var response = type == 'following'
        ? await friendsList(userId, count, cursor: cursor)
        : await followersList(userId, count, cursor: cursor);

    return Follows(
      cursorBottom: response.nextCursorStr,
      cursorTop: response.previousCursorStr,
      users: response.users?.map((e) => UserWithExtra.fromJson(e.toJson())).toList() ?? [],
    );
  }

  static bool isNotPromoted(Map<String, dynamic> item) {
    final bool entryIdContainsPromoted = item['entryId']?.contains("promoted") ?? false;
    final bool hasPromotedMetadata = item['item']?['itemContent']?.containsKey("promotedMetadata") ?? false;
    return !(entryIdContainsPromoted || hasPromotedMetadata);
  }

  static List<TweetChain> createTweetChains(List<dynamic> addEntries) {
    List<TweetChain> replies = [];

    for (var entry in addEntries) {
      var entryId = entry['entryId'] as String;
      if (entryId.startsWith('tweet-')) {
        final result = entry['content']?['itemContent']?['tweet_results']?['result'];
        final id = result?['rest_id'] ?? result?['tweet']?['rest_id'];

        if (id != null) {
          replies.add(TweetChain(id: id, tweets: [TweetWithCard.fromGraphqlJson(result)], isPinned: false));
        } else {
          // Deleted posts come as an empty result, so no reason is given
          replies.add(TweetChain(
              id: entryId.substring(6), tweets: [TweetWithCard.tombstone(result?['tombstone'] ?? {})], isPinned: false));
        }
      }

      if (entryId.startsWith('cursor-bottom') || entryId.startsWith('cursor-showMore')) {
        // TODO: Use as the "next page" cursor
      }

      if (entryId.startsWith('conversationthread')) {
        List<TweetWithCard> tweets = [];

        // TODO: This is missing tombstone support
        for (var item in entry['content']['items'].where((e) => isNotPromoted(e))) {
          var itemType = item['item']?['itemContent']?['itemType'];
          if (itemType == 'TimelineTweet') {
            if (item['item']['itemContent']['tweet_results']?['result'] != null) {
              tweets.add(TweetWithCard.fromGraphqlJson(item['item']['itemContent']['tweet_results']['result']));
            }
          }
        }

        // TODO: There must be a better way of getting the conversation ID
        replies.add(TweetChain(id: entryId.replaceFirst('conversationthread-', ''), tweets: tweets, isPinned: false));
      }
    }

    return replies;
  }

  /// X sends an empty `tweet_results` for a post it cannot show (the photos of @grok): skip it rather than fail the page.
  static TweetChain? _singleTweetChain(Map<String, dynamic>? result, bool isPinned) {
    final id = (result?['rest_id'] ?? result?['tweet']?['rest_id']) as String?;
    if (result == null || id == null) return null;

    return TweetChain(id: id, tweets: [TweetWithCard.fromGraphqlJson(result)], isPinned: isPinned);
  }

  static List<TweetChain> createTweets(List<dynamic> addEntries, [bool isPinned = false]) {
    List<TweetChain> replies = [];

    for (var entry in addEntries) {
      var entryId = entry['entryId'] as String;
      if (entryId.startsWith('tweet-')) {
        final chain = _singleTweetChain(entry['content']?['itemContent']?['tweet_results']?['result'], isPinned);
        if (chain != null) replies.add(chain);
      } else if (entryId.startsWith('profile-grid-') || entryId.startsWith('profile-photo-grid-')) {
        // We got a tweet queried from the media tab (videos or photos)
        for (var mediaTweet in entry['content']?['items'] ?? const []) {
          final chain = _singleTweetChain(mediaTweet['item']?['itemContent']?['tweet_results']?['result'], isPinned);
          if (chain != null) replies.add(chain);
        }
      }

      if (entryId.startsWith('cursor-bottom') || entryId.startsWith('cursor-showMore')) {
        // TODO: Use as the "next page" cursor
      }

      // The threads of a profile, and those of a list: a post of a member with the posts around it
      final conversation = RegExp(r'^(profile-(originals-)?|list-)conversation-').firstMatch(entryId);
      if (conversation != null) {
        List<TweetWithCard> tweets = [];

        // TODO: This is missing tombstone support
        for (var item in _objects(entry['content']?['items'])) {
          var itemType = item['item']?['itemContent']?['itemType'];
          if (itemType == 'TimelineTweet') {
            final result = item['item']?['itemContent']?['tweet_results']?['result'];
            if (result != null) {
              tweets.add(TweetWithCard.fromGraphqlJson(result));
            }
          }
        }

        // TODO: There must be a better way of getting the conversation ID
        replies.add(TweetChain(id: entryId.substring(conversation.end), tweets: tweets, isPinned: false));
      }
    }
    return replies;
  }

  static Future<TweetStatus> getTweet(String id, {String? cursor}) async {
    Map<String, dynamic> defaultParam = {
      "variables": jsonEncode({
        "focalTweetId": "0",
        "with_rux_injections": false,
        "rankingMode": "Relevance",
        "includePromotedContent": true,
        "withCommunity": true,
        "withQuickPromoteEligibilityTweetFields": true,
        "withBirdwatchNotes": true,
        "withVoice": true,
      }),
      "features": jsonEncode(_timelineFeatures),
      "fieldToggles": jsonEncode({
        "withPayments": false,
        "withDmBlocks": false,
        "withArticleRichContentState": true,
        "withArticlePlainText": false,
        "withArticleSummaryText": true,
        "withArticleVoiceOver": true,
        "withGrokAnalyze": false,
        "withDisallowedReplyControls": false,
      }),
    };

    Map<String, dynamic> variables = json.decode(defaultParam["variables"].toString());
    variables["focalTweetId"] = id;

    if (cursor != null) {
      variables['cursor'] = cursor;
      variables['referrer'] = 'tweet';
    }

    defaultParam["variables"] = json.encode(variables);

    var response = await _twitterApi.client.get(
      Uri.https('x.com', '/i/api/graphql/lAupyVZsL-_LtGuRfwzAaQ/TweetDetail', defaultParam),
    );

    return parseTweetDetail(json.decode(response.body) as Map<String, dynamic>);
  }

  /// Reads a TweetDetail body: the focal tweet and the conversation under it.
  static TweetStatus parseTweetDetail(Map<String, dynamic> result) {
    var instructions = List.from(result['data']?['threaded_conversation_with_injections_v2']?['instructions'] ?? []);
    if (instructions.isEmpty) {
      return TweetStatus(chains: [], cursorBottom: null, cursorTop: null);
    }

    var addEntriesInstructions = instructions.firstWhereOrNull((e) => e['type'] == 'TimelineAddEntries');
    if (addEntriesInstructions == null) {
      return TweetStatus(chains: [], cursorBottom: null, cursorTop: null);
    }

    var addEntries = List.from(addEntriesInstructions['entries']);
    var repEntries = List.from(instructions.where((e) => e['type'] == 'TimelineReplaceEntry'));

    // TODO: Could this use createUnconversationedChains at some point?
    var chains = createTweetChains(addEntries);

    String? cursorBottom = _endsAtBottom(instructions) ? null : getCursor(addEntries, repEntries, 'cursor-bottom', 'Bottom');
    String? cursorTop = getCursor(addEntries, repEntries, 'cursor-top', 'Top');

    return TweetStatus(chains: chains, cursorBottom: cursorBottom, cursorTop: cursorTop);
  }

  /// X still hands a Bottom cursor when nothing follows, but then ends the timeline at the bottom too, and the
  /// website does not ask for the next page.
  static bool _endsAtBottom(List<dynamic> instructions) =>
      instructions.any((e) => e['type'] == 'TimelineTerminateTimeline' && e['direction'] == 'Bottom');

  /// What the website sends for a typed search, tab by tab.
  static Uri _searchUri(String query, String product, int count, String? cursor) {
    return Uri.https('x.com', '/i/api/graphql/sWZ1gDRWJeyq091NSuyu8A/SearchTimeline', {
      'variables': jsonEncode({
        "rawQuery": query,
        "count": count,
        "cursor": ?cursor,
        "querySource": "typed_query",
        "product": product,
        "withGrokTranslatedBio": product == "People" || product == "Top",
        "withQuickPromoteEligibilityTweetFields": false,
      }),
      'features': jsonEncode(_timelineFeatures),
    });
  }

  static Future<TweetStatus> searchTweets(
    String query, {
    int limit = 20,
    String? cursor,
    String product = "Latest",
  }) async {
    var response = await _twitterApi.client.get(_searchUri(query, product, limit, cursor));
    return parseSearchTimeline(
      json.decode(response.body) as Map<String, dynamic>,
      product: product,
    );
  }

  /// Reads a SearchTimeline body. The Media tab answers with a grid of modules
  /// rather than a list of entries, hence the branch.
  static TweetStatus parseSearchTimeline(
    Map<String, dynamic> result, {
    String product = "Latest",
  }) {
    var timeline = result['data']?['search_by_raw_query']?['search_timeline'];
    final error = XApiError.fromBody(result);
    if (timeline?['timeline'] == null) {
      return error == null ? TweetStatus(chains: [], cursorBottom: null, cursorTop: null) : throw error;
    }

    final status = product == "Media"
        ? _createChainsFromGridModule(timeline)
        : createUnconversationedChainsGraphql(timeline, 'tweet', [], true);
    return status.withError(error);
  }

  static const Map<String, bool> _communityFeatures = {
    "c9s_list_members_action_api_enabled": false,
    "c9s_superc9s_indication_enabled": false,
  };

  static Future<Community> getCommunity(String id) async {
    final uri = Uri.https('x.com', '/i/api/graphql/-ElI1vg3dYbttVMhBhGdLw/CommunityQuery', {
      'variables': jsonEncode({'communityId': id}),
      'features': jsonEncode(_communityFeatures),
    });
    final response = await _twitterApi.client.get(uri);
    return Community.fromGraphql(jsonDecode(response.body) as Map<String, dynamic>) ?? (throw NotFoundException());
  }

  static Future<TweetStatus> getCommunityTweets(String id,
      {String? cursor, CommunityRanking ranking = CommunityRanking.top}) async {
    final uri = Uri.https('x.com', '/i/api/graphql/vg996pAgb55qJhjvxOu18g/CommunityTweetsTimeline', {
      'variables': jsonEncode({
        'communityId': id,
        'count': 20,
        'cursor': ?cursor,
        'displayLocation': 'Community',
        'rankingMode': ranking.rankingMode,
        'withCommunity': true,
      }),
      'features': jsonEncode(_timelineFeatures),
    });
    final response = await _twitterApi.client.get(uri);
    return parseCommunityTimeline(jsonDecode(response.body) as Map<String, dynamic>);
  }

  static Future<CursorPage<String, UserWithExtra>> getCommunityMembers(String id, {String? cursor}) async {
    final uri = Uri.https('x.com', '/i/api/graphql/woAp_YdzAdqnWDrqLTNpAw/membersSliceTimeline_Query', {
      'variables': jsonEncode({'communityId': id, 'cursor': cursor}),
    });
    final response = await _twitterApi.client.get(uri);
    return parseCommunityMembers(jsonDecode(response.body) as Map<String, dynamic>);
  }

  static CursorPage<String, UserWithExtra> parseCommunityMembers(Map<String, dynamic> body) {
    final slice = body['data']?['communityResults']?['result']?['members_slice'];
    final items = slice?['items_results'];
    return (
      items: _shownUsers((items is List ? items : const []).map((item) => item is Map ? item['result'] : null)),
      nextCursor: slice?['slice_info']?['next_cursor'] as String?,
    );
  }

  /// Keeps the users that can be shown. A user needs a handle to be opened and a name to be shown.
  static List<UserWithExtra> _shownUsers(Iterable<dynamic> results) => results
      .whereType<Map<String, dynamic>>()
      .where((user) => user['rest_id'] != null && user['core']?['screen_name'] != null)
      .where((user) => user['core']?['name'] != null)
      .map(UserWithExtra.fromNonLegacyJson)
      .toList(growable: false);

  static Future<CursorPage<String, Community>> searchCommunities(String query, {String? cursor}) async {
    final uri = Uri.https('x.com', '/i/api/graphql/HKgnJbw10TZW41Na4ToaSw/CommunitiesSearchQuery', {
      'variables': jsonEncode({'query': query, 'cursor': cursor}),
    });
    final response = await _twitterApi.client.get(uri);
    return parseCommunitiesSearch(jsonDecode(response.body) as Map<String, dynamic>);
  }

  static CursorPage<String, Community> parseCommunitiesSearch(Map<String, dynamic> body) {
    final slice = body['data']?['communities_search_slice'];
    final items = slice?['items_results'];
    return (
      items: (items is List ? items : const [])
          .map((item) => Community.fromResult(item is Map ? item['result'] : null))
          .nonNulls
          .toList(growable: false),
      nextCursor: slice?['slice_info']?['next_cursor'] as String?,
    );
  }

  static TweetStatus parseCommunityTimeline(Map<String, dynamic> body) {
    final timeline = body['data']?['communityResults']?['result']?['ranked_community_timeline'];
    if (timeline is! Map<String, dynamic> || timeline['timeline']?['instructions'] is! List) {
      return TweetStatus(chains: [], cursorBottom: null, cursorTop: null);
    }
    return createUnconversationedChainsGraphql(timeline, 'tweet', [], true);
  }

  static const Map<String, bool> _listFeatures = {
    "profile_label_improvements_pcf_label_in_post_enabled": true,
    "responsive_web_graphql_timeline_navigation_enabled": true,
    "responsive_web_profile_redirect_enabled": true,
    "rweb_tipjar_consumption_enabled": false,
    "verified_phone_label_enabled": false,
  };

  static Future<XList> getList(String id) async {
    final uri = Uri.https('x.com', '/i/api/graphql/T-YE5ZY0cd0UVtWu8AP04Q/ListByRestId', {
      'variables': jsonEncode({'listId': id}),
      'features': jsonEncode(_listFeatures),
    });
    final response = await _twitterApi.client.get(uri);
    return XList.fromGraphql(jsonDecode(response.body) as Map<String, dynamic>) ?? (throw NotFoundException());
  }

  /// The latest posts of the members of a list.
  static Future<TweetStatus> getListTweets(String id, {String? cursor}) async {
    final response = await _twitterApi.client.get(_listTimelineUri('7yT614JXCjkdG42WhigQ6A/ListLatestTweetsTimeline', id, cursor));
    return parseListTweets(jsonDecode(response.body) as Map<String, dynamic>);
  }

  static Future<CursorPage<String, UserWithExtra>> getListMembers(String id, {String? cursor}) async {
    final response = await _twitterApi.client.get(_listTimelineUri('OIEG37iplCmNuZ89h_jMeg/ListMembers', id, cursor));
    return parseListMembers(jsonDecode(response.body) as Map<String, dynamic>);
  }

  static Future<CursorPage<String, UserWithExtra>> getListFollowers(String id, {String? cursor}) async {
    final response =
        await _twitterApi.client.get(_listTimelineUri('4wrnwj9NviCAd7ucMjSFBw/ListSubscribers', id, cursor));
    return parseListFollowers(jsonDecode(response.body) as Map<String, dynamic>);
  }

  static Uri _listTimelineUri(String path, String id, String? cursor) =>
      Uri.https('x.com', '/i/api/graphql/$path', {
        'variables': jsonEncode({'listId': id, 'count': 20, 'cursor': ?cursor}),
        'features': jsonEncode(_timelineFeatures),
      });

  static TweetStatus parseListTweets(Map<String, dynamic> body) {
    final instructions = _objects(body['data']?['list']?['tweets_timeline']?['timeline']?['instructions']).toList();
    final entries = _addedEntries(instructions);
    return TweetStatus(
      chains: createTweets(entries),
      cursorBottom: _nextCursor(instructions),
      cursorTop: null,
    );
  }

  static CursorPage<String, UserWithExtra> parseListMembers(Map<String, dynamic> body) =>
      _parseListUsers(body['data']?['list']?['members_timeline']);

  static CursorPage<String, UserWithExtra> parseListFollowers(Map<String, dynamic> body) =>
      _parseListUsers(body['data']?['list']?['subscribers_timeline']);

  /// Reads a page of the members or of the followers of a list.
  static CursorPage<String, UserWithExtra> _parseListUsers(dynamic timeline) {
    final instructions = _objects(timeline?['timeline']?['instructions']).toList();
    return (
      items: _shownUsers(
        _addedEntries(instructions).map((entry) => entry['content']?['itemContent']?['user_results']?['result']),
      ),
      nextCursor: _nextCursor(instructions),
    );
  }

  static Future<CursorPage<String, XList>> searchLists(String query, {String? cursor}) async {
    final response = await _twitterApi.client.get(_searchUri(query, 'Lists', 20, cursor));
    return parseListsSearch(jsonDecode(response.body) as Map<String, dynamic>);
  }

  /// Reads the Lists tab of a search. The first page puts the lists in a module. The next pages add theirs to it.
  static CursorPage<String, XList> parseListsSearch(Map<String, dynamic> body) {
    final instructions =
        _objects(body['data']?['search_by_raw_query']?['search_timeline']?['timeline']?['instructions']).toList();
    return (
      items: _moduleItems(instructions)
          .map((item) => XList.fromResult(item['item']?['itemContent']?['list']))
          .nonNulls
          .toList(growable: false),
      nextCursor: _nextCursor(instructions),
    );
  }

  /// The items in the modules of a page, and the items the page adds to the modules of an earlier page.
  static List<Map<String, dynamic>> _moduleItems(List<Map<String, dynamic>> instructions) => [
    ..._addedEntries(instructions).expand((entry) => _objects(entry['content']?['items'])),
    ...instructions
        .where((instruction) => instruction['type'] == 'TimelineAddToModule')
        .expand((instruction) => _objects(instruction['moduleItems'])),
  ];

  static List<Map<String, dynamic>> _addedEntries(dynamic instructions) => _objects(instructions)
      .where((instruction) => instruction['type'] == 'TimelineAddEntries')
      .expand((instruction) => _objects(instruction['entries']))
      .toList();

  /// The cursor of the next page, or null when the page is the last.
  static String? _nextCursor(List<Map<String, dynamic>> instructions) =>
      _endsAtBottom(instructions) ? null : _bottomCursor(_addedEntries(instructions));

  /// Finds the Bottom cursor. Unlike getCursor, it does not fail when some entries have another shape.
  static String? _bottomCursor(List<Map<String, dynamic>> entries) => entries
      .map((entry) => entry['content'])
      .whereType<Map<String, dynamic>>()
      .firstWhereOrNull((content) => content['cursorType'] == 'Bottom')?['value'] as String?;

  static Iterable<Map<String, dynamic>> _objects(dynamic list) =>
      (list is List ? list : const []).whereType<Map<String, dynamic>>();

  static TweetStatus _createChainsFromGridModule(Map<String, dynamic> timeline) {
    var instructions = List.from(timeline['timeline']?['instructions'] ?? []);
    var addEntries = List.from(
        instructions.firstWhereOrNull((e) => e['type'] == 'TimelineAddEntries')?['entries'] ?? []);
    var addModItems = List.from(
        instructions.firstWhereOrNull((e) => e['type'] == 'TimelineAddToModule')?['moduleItems'] ?? []);
    var repEntries = List.from(instructions.where((e) => e['type'] == 'TimelineReplaceEntry'));

    String? cursorBottom = getCursor(addEntries, repEntries, 'cursor-bottom', 'Bottom');
    String? cursorTop = getCursor(addEntries, repEntries, 'cursor-top', 'Top');

    var moduleItems = [
      ...addEntries
          .where((e) => e['content']?['entryType'] == 'TimelineTimelineModule')
          .expand((e) => List.from(e['content']?['items'] ?? [])),
      ...addModItems,
    ];

    List<TweetChain> chains = [];
    for (var item in moduleItems) {
      var result = item['item']?['itemContent']?['tweet_results']?['result'] ??
          item['item']?['content']?['tweetResult']?['result'] ??
          item['item']?['content']?['tweet_results']?['result'];
      result = result?['rest_id'] != null ? result : result?['tweet'];
      if (result?['rest_id'] == null) continue;
      chains.add(TweetChain(
          id: result['rest_id'], tweets: [TweetWithCard.fromGraphqlJson(result)], isPinned: false));
    }

    return TweetStatus(chains: chains, cursorBottom: cursorBottom, cursorTop: cursorTop);
  }

  static Future<List<UserWithExtra>> searchUsers(String query, {int limit = 20, String? cursor}) async {
    var response = await _twitterApi.client.get(_searchUri(query, 'People', limit, cursor));
    if (response.body.isEmpty) {
      return [];
    }

    var result = json.decode(response.body);
    if (result.isEmpty) {
      return [];
    }

    List instructions = List.from(
      result?['data']?['search_by_raw_query']?['search_timeline']?['timeline']?['instructions'] ?? [],
    );
    if (instructions.isEmpty) {
      return [];
    }
    List addEntries = List.from(
      instructions.firstWhere((e) => e['type'] == 'TimelineAddEntries', orElse: () => null)?['entries'] ?? [],
    );
    if (addEntries.isEmpty) {
      return [];
    }

    return addEntries
        .where((entry) => entry['entryId']?.startsWith('user-'))
        .map((entry) => entry['content']?['itemContent']?['user_results']?['result'])
        .whereType<Map<String, dynamic>>()
        .where((result) => result['rest_id'] != null)
        .map(UserWithExtra.fromNonLegacyJson)
        .toList();
  }

  static Future<List<TrendLocation>> getTrendLocations() async {
    var result = await _cache.getOrCreateAsJSON('trends.locations', const Duration(days: 2), () async {
      var locations = await _twitterApi.trendsService.available();

      return jsonEncode(locations.map((e) => e.toJson()).toList());
    });

    return List.from(jsonDecode(result)).map((e) => TrendLocation.fromJson(e)).toList(growable: false);
  }

  static Future<List<Trends>> getTrends(int location) async {
    var result = await _cache.getOrCreateAsJSON('trends.$location', const Duration(minutes: 2), () async {
      var trends = await _twitterApi.trendsService.place(id: location);

      return jsonEncode(trends.map((e) => e.toJson()).toList());
    });

    return List.from(jsonDecode(result)).map((e) => Trends.fromJson(e)).toList(growable: false);
  }

  static Future<TweetStatus> getTimelineTweets(
    String type, {
    List<String>? pinnedTweets,
    int count = 20,
    String? cursor,
    bool includeReplies = true,
    bool includeRetweets = true,
    required int Function() getTweetsCounter,
    required void Function() incrementTweetsCounter,
  }) async {
    bool showPinnedTweet = true;
    Map<String, Object> defaultUserTweetsParam = {
      "variables": jsonEncode({
        "count": count,
        "cursor": ?cursor,
        "includePromotedContent": true,
        // Only sent by the website when the timeline is first opened
        if (cursor == null) "requestContext": "launch",
        "withCommunity": true,
      }),
      "features": jsonEncode(_timelineFeatures),
      "fieldToggles": jsonEncode({"withPayments": false}),
    };

    var response = await _twitterApi.client.get(
      Uri.https('x.com', '/i/api/graphql/gAjp1FPX2H4BOg7InW6LUA/HomeTimeline', defaultUserTweetsParam),
    );
    var result = json.decode(response.body);
    //if this page is not first one on the profile page, dont add pinned tweet
    if (cursor != null) showPinnedTweet = false;
    return createTimelineChains(
      result,
      'tweet',
      pinnedTweets ?? [],
      includeReplies == false,
      includeReplies,
      showPinnedTweet,
      getTweetsCounter,
      incrementTweetsCounter,
    );
  }

  static const _postsVariables = {
    "includePromotedContent": true,
    "withQuickPromoteEligibilityTweetFields": true,
    "withVoice": true,
  };

  static const _mediaVariables = {
    "includePromotedContent": false,
    "withClientEventToken": false,
    "withBirdwatchNotes": false,
    "withVoice": true,
  };

  /// The web's Media tab is split in two requests: videos (`media`) and photos.
  static ({String path, Map<String, Object> variables}) _userTimeline(String type, bool includeReplies) {
    return switch (type) {
      "media" => (path: "/i/api/graphql/_p8I37DFdQ7nwUfwmjpu2Q/UserVideoTimeline", variables: _mediaVariables),
      "photos" => (path: "/i/api/graphql/qoIf8Yc1tRoLCwdnbrS56g/UserPhotoTimeline", variables: _mediaVariables),
      _ when includeReplies => (
          path: "/i/api/graphql/JttRpZ1SFc67ffAiIdivOw/UserTweetsAndReplies",
          variables: {..._postsVariables, "withCommunity": true},
        ),
      _ => (path: "/i/api/graphql/keNl-IeO-93-eEGwf92lug/UserOriginalsTimeline", variables: _postsVariables),
    };
  }

  static Future<TweetStatus> getTweets(
    String id,
    String type,
    List<String> pinnedTweets, {
    int count = 10,
    String? cursor,
    bool includeReplies = true,
    bool includeRetweets = true,
    required int Function() getTweetsCounter,
    required void Function() incrementTweetsCounter,
  }) async {
    bool showPinnedTweet = true;
    var query = {...defaultParams, 'count': count.toString()};

    final timeline = _userTimeline(type, includeReplies);
    Map<String, Object> defaultUserTweetsParam = {
      "variables": jsonEncode({...timeline.variables, "userId": id, "count": count, "cursor": ?cursor}),
      "features": jsonEncode(_timelineFeatures),
      "fieldToggles": jsonEncode({"withPayments": false, "withArticlePlainText": false}),
    };
    final path = timeline.path;

    var response = await _twitterApi.client.get(Uri.https('x.com', path, defaultUserTweetsParam));

    if (cursor != null) {
      query['cursor'] = cursor;
    }

    var result = json.decode(response.body);

    //if this page is not first one on the profile page, dont add pinned tweet
    if (cursor != null) showPinnedTweet = false;
    return createUnconversationedChains(
      result,
      'tweet',
      pinnedTweets,
      includeReplies == false,
      includeReplies,
      showPinnedTweet,
      getTweetsCounter,
      incrementTweetsCounter,
    );
  }

  static String? getCursor(List<dynamic> addEntries, List<dynamic> repEntries, String legacyType, String type) {
    String? cursor;

    Map<String, dynamic>? cursorEntry;

    var isLegacyCursor = addEntries.any((element) => element['entryId'].startsWith('cursor'));
    if (isLegacyCursor) {
      cursorEntry = addEntries.firstWhere((e) => e['entryId'].contains(legacyType), orElse: () => null);
    } else {
      cursorEntry = addEntries
          .where((e) => e['entryId'].startsWith('sq-C'))
          .firstWhere((e) => e['content']['operation']['cursor']['cursorType'] == type, orElse: () => null);
    }

    if (cursorEntry != null) {
      var content = cursorEntry['content'];
      if (content.containsKey('value')) {
        cursor = content['value'];
      } else if (content.containsKey('operation')) {
        cursor = content['operation']['cursor']['value'];
      } else {
        cursor = content['itemContent']['value'];
      }
    } else {
      // Look for a "replaceEntry" with the cursor
      var cursorReplaceEntry = repEntries.firstWhere(
        (e) => e.containsKey('replaceEntry')
            ? e['replaceEntry']['entryIdToReplace'].contains(type)
            : e['entry']['content']['cursorType'].contains(type),
        orElse: () => null,
      );

      if (cursorReplaceEntry != null) {
        cursor = cursorReplaceEntry.containsKey('replaceEntry')
            ? cursorReplaceEntry['replaceEntry']['entry']['content']['operation']['cursor']['value']
            : cursorReplaceEntry['entry']['content']['value'];
      }
    }

    return cursor;
  }

  static TweetStatus createUnconversationedChainsGraphql(
    Map<String, dynamic> result,
    String tweetIndicator,
    List<String> pinnedTweets,
    bool mapToThreads,
  ) {
    var instructions = List.from(result['timeline']['instructions']);
    if (instructions.isEmpty || !instructions.any((e) => e['type'] == 'TimelineAddEntries')) {
      return TweetStatus(chains: [], cursorBottom: null, cursorTop: null);
    }

    var addEntries = List.from(instructions.firstWhere((e) => e['type'] == 'TimelineAddEntries')['entries']);
    var repEntries = List.from(instructions.where((e) => e['type'] == 'TimelineReplaceEntry'));

    String? cursorBottom = getCursor(addEntries, repEntries, 'cursor-bottom', 'Bottom');
    String? cursorTop = getCursor(addEntries, repEntries, 'cursor-top', 'Top');

    var tweets = _createTweetsGraphql(tweetIndicator, addEntries);

    // First, get all the IDs of the tweets we need to display.
    String? entryRestId(dynamic e) {
      var result = e['content']?['itemContent']?['tweet_results']?['result'];
      return result?['rest_id'] ?? result?['tweet']?['rest_id'];
    }

    var tweetEntries = addEntries
        .where((e) => e['entryId'].contains(tweetIndicator) && entryRestId(e) != null)
        .sorted((a, b) => b['sortIndex'].compareTo(a['sortIndex']))
        .map(entryRestId)
        .cast<String?>()
        .toList();

    Map<String, List<TweetWithCard>> conversations = tweets.values.where((e) => tweetEntries.contains(e.idStr)).groupBy(
      (e) {
        // TODO: I don't think a flag is the right way to handle this
        if (mapToThreads) {
          // Then group the tweets-to-display by their conversation ID
          return e.conversationIdStr;
        }

        return e.idStr;
      },
    ).cast<String, List<TweetWithCard>>();

    List<TweetChain> chains = [];

    // Order all the conversations by newest first (assuming the ID is an incrementing key), and create a chain from them
    for (var conversation in conversations.entries.sorted((a, b) => b.key.compareTo(a.key))) {
      var chainTweets = conversation.value.sorted((a, b) => a.idStr!.compareTo(b.idStr!)).toList();

      chains.add(TweetChain(id: conversation.key, tweets: chainTweets, isPinned: false));
    }

    // If we want to show pinned tweets, add them before the chains that we already have
    if (pinnedTweets.isNotEmpty) {
      for (var id in pinnedTweets) {
        // It's possible for the pinned tweet to either not exist, or not be returned, so handle that
        if (tweets.containsKey(id)) {
          chains.insert(0, TweetChain(id: id, tweets: [tweets[id]!], isPinned: true));
        }
      }
    }

    return TweetStatus(chains: chains, cursorBottom: cursorBottom, cursorTop: cursorTop);
  }

  static TweetStatus createUnconversationedChains(
    Map<String, dynamic> result,
    String tweetIndicator,
    List<String> pinnedTweets,
    bool mapToThreads,
    bool includeReplies,
    bool showPinnedTweet,
    int Function() getTweetsCounter,
    void Function() increaseTweetCounter,
  ) {
    final timeline = result["data"]["user"]["result"]["timeline_v2"] ?? result["data"]["user"]["result"]["timeline"];
    var instructions = List.from(timeline['timeline']?['instructions'] ?? []);
    var addEntriesInstructions = instructions.firstWhereOrNull((e) => e['type'] == 'TimelineAddEntries');
    var addModEntriesInstructions = instructions.firstWhereOrNull((e) => e['type'] == 'TimelineAddToModule');
    List addModEntries = List.from(addModEntriesInstructions?['moduleItems'] ?? []);

    if (addEntriesInstructions == null && addModEntries.isEmpty) {
      return TweetStatus(chains: [], cursorBottom: null, cursorTop: null);
    }

    var addPinnedTweetsInstructions = instructions.firstWhereOrNull((e) => e['type'] == 'TimelinePinEntry');
    var addEntries = List.from(addEntriesInstructions?['entries'] ?? []);
    var repEntries = List.from(instructions.where((e) => e['type'] == 'TimelineReplaceEntry'));
    List addPinnedEntries = List<dynamic>.empty(growable: true);
    if (addPinnedTweetsInstructions != null) {
      addPinnedEntries.add(addPinnedTweetsInstructions['entry']);
    }

    String? cursorBottom = getCursor(addEntries, repEntries, 'cursor-bottom', 'Bottom');
    String? cursorTop = getCursor(addEntries, repEntries, 'cursor-top', 'Top');

    var chains = createTweets(addEntries);
    // var debugTweets = json.encode(chains);
    //var debugTweets2 = json.encode(addEntries);
    var pinnedChains = createTweets(addPinnedEntries, true);

    for (final addModEntry in addModEntries) {
      final entryId = addModEntry['entryId'] as String? ?? addModEntry['entry_id'] as String? ?? '';
      if (entryId.startsWith('profile-grid-') || entryId.startsWith('profile-photo-grid-')) {
        Map<String, dynamic>? result = addModEntry['item']?['content']?['tweetResult']?['result'];
        result ??= addModEntry['item']?['itemContent']?['tweet_results']?['result'];
        result ??= addModEntry['item']?['content']?['tweet_results']?['result'];
        if (result != null) {
          result = result['rest_id'] != null ? result : result['tweet'];
          if (result != null) {
            chains.add(TweetChain(id: result['rest_id'], tweets: [TweetWithCard.fromGraphqlJson(result)], isPinned: false));
          }
        }
      }
    }

    //If we want to show pinned tweets, add them before the others that we already have
    if (pinnedTweets.isNotEmpty & showPinnedTweet) {
      chains.insertAll(0, pinnedChains);
    }
    //To prevent infinte loading of tweets while filtering via regex , we have to count added tweets.
    //(infinite loading originating in paged_silver_builder.dart at line 246)
    //As soon as there is no tweet left that passes regex critera and we also reached maximum attemps
    //to find them, than stop loading more.
    if (chains.length < 5) {
      increaseTweetCounter();
      if (getTweetsCounter() > 5) {
        cursorBottom = null;
      }
    }
    return TweetStatus(chains: chains, cursorBottom: cursorBottom, cursorTop: cursorTop);
  }

  static TweetStatus createTimelineChains(
    Map<String, dynamic> result,
    String tweetIndicator,
    List<String> pinnedTweets,
    bool mapToThreads,
    bool includeReplies,
    bool showPinnedTweet,
    int Function() getTweetsCounter,
    void Function() increaseTweetCounter,
  ) {
    var instructions = List.from(result["data"]["home"]["home_timeline_urt"]['instructions']);
    var addEntriesInstructions = instructions.firstWhereOrNull((e) => e['type'] == 'TimelineAddEntries');
    if (addEntriesInstructions == null) {
      return TweetStatus(chains: [], cursorBottom: null, cursorTop: null);
    }
    var addPinnedTweetsInstructions = instructions.firstWhereOrNull((e) => e['type'] == 'TimelinePinEntry');
    var addEntries = List.from(addEntriesInstructions['entries']);
    var repEntries = List.from(instructions.where((e) => e['type'] == 'TimelineReplaceEntry'));
    List addPinnedEntries = List<dynamic>.empty(growable: true);
    if (addPinnedTweetsInstructions != null) {
      addPinnedEntries.add(addPinnedTweetsInstructions['entry']);
    }

    String? cursorBottom = getCursor(addEntries, repEntries, 'cursor-bottom', 'Bottom');
    String? cursorTop = getCursor(addEntries, repEntries, 'cursor-top', 'Top');
    var chains = createTweets(addEntries);
    // var debugTweets = json.encode(chains);
    //var debugTweets2 = json.encode(addEntries);
    var pinnedChains = createTweets(addPinnedEntries, true);

    //If we want to show pinned tweets, add them before the others that we already have
    if (pinnedTweets.isNotEmpty & showPinnedTweet) {
      chains.insertAll(0, pinnedChains);
    }
    //To prevent infinte loading of tweets while filtering via regex , we have to count added tweets.
    //(infinite loading originating in paged_silver_builder.dart at line 246)
    //As soon as there is no tweet left that passes regex critera and we also reached maximum attemps
    //to find them, than stop loading more.
    if (chains.length < 5) {
      increaseTweetCounter();
      if (getTweetsCounter() > 5) {
        cursorBottom = null;
      }
    }

    return TweetStatus(chains: chains, cursorBottom: cursorBottom, cursorTop: cursorTop);
  }

  static Map<String, TweetWithCard> _createTweetsGraphql(
    String entryPrefix,
    List<dynamic> allTweets,
  ) {
    bool includeTweet(dynamic t) {
      // Exclude any items that aren't tweets
      if (!t['entryId'].startsWith(entryPrefix)) {
        return false;
      }

      if (t['content']['itemContent']['promotedMetadata'] != null) {
        return false;
      }

      if (t['content']?['itemContent']?['tweet_results']?['result'] == null) {
        return false;
      }

      return true;
    }

    var filteredTweets = allTweets.where(includeTweet);

    var globalTweets = List.from(
      filteredTweets.map((e) {
        var elm = e['content']['itemContent']['tweet_results']['result'];
        if (elm['rest_id'] == null && elm['tweet'] != null) {
          elm = elm['tweet'];
        }

        return elm;
      }),
    );

    var tweets = [];
    try {
      tweets = globalTweets.map((e) => TweetWithCard.fromGraphqlJson(e)).toList();
    } catch (exc) {
      rethrow;
    }

    return {for (var e in tweets) e.idStr: e};
  }

  static Future<Map<String, dynamic>> getBroadcastDetails(String key) async {
    var response = await _twitterApi.client.get(Uri.https('twitter.com', '/i/api/1.1/live_video_stream/status/$key'));

    return json.decode(response.body);
  }

  static const Map<String, bool> _spaceFeatures = {
    "spaces_2022_h2_spaces_communities": true,
    "spaces_2022_h2_clipping": true,
    "creator_subscriptions_tweet_preview_api_enabled": true,
    "profile_label_improvements_pcf_label_in_post_enabled": true,
    "responsive_web_profile_redirect_enabled": true,
    "rweb_tipjar_consumption_enabled": false,
    "verified_phone_label_enabled": false,
    "premium_content_api_read_enabled": false,
    "communities_web_enable_tweet_community_results_fetch": true,
    "c9s_tweet_anatomy_moderator_badge_enabled": true,
    "responsive_web_grok_analyze_button_fetch_trends_enabled": false,
    "responsive_web_grok_analyze_post_followups_enabled": true,
    "rweb_cashtags_composer_attachment_enabled": true,
    "responsive_web_jetfuel_frame": true,
    "rweb_sports_post_context_enabled": false,
    "responsive_web_grok_share_attachment_enabled": true,
    "responsive_web_grok_annotations_enabled": true,
    "articles_preview_enabled": true,
    "responsive_web_edit_tweet_api_enabled": true,
    "rweb_conversational_replies_downvote_enabled": false,
    "graphql_is_translatable_rweb_tweet_is_translatable_enabled": true,
    "view_counts_everywhere_api_enabled": true,
    "longform_notetweets_consumption_enabled": true,
    "responsive_web_twitter_article_tweet_consumption_enabled": true,
    "content_disclosure_indicator_enabled": true,
    "content_disclosure_ai_generated_indicator_enabled": true,
    "responsive_web_grok_show_grok_translated_post": true,
    "responsive_web_grok_analysis_button_from_backend": true,
    "post_ctas_fetch_enabled": true,
    "x_elections_post_context_enabled": true,
    "rweb_cashtags_enabled": true,
    "freedom_of_speech_not_reach_fetch_enabled": true,
    "standardized_nudges_misinfo": true,
    "tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled": true,
    "longform_notetweets_rich_text_read_enabled": true,
    "longform_notetweets_inline_media_enabled": false,
    "responsive_web_nested_quote_preview_enabled": true,
    "responsive_web_grok_image_annotation_enabled": true,
    "responsive_web_grok_imagine_annotation_enabled": true,
    "responsive_web_made_on_x_label_enabled": false,
    "responsive_web_graphql_timeline_navigation_enabled": true,
    "responsive_web_grok_community_note_auto_translation_is_enabled": true,
  };

  static Future<Space> getSpace(String id) async {
    final uri = Uri.https('x.com', '/i/api/graphql/zm3JmUpYWDXIUsf_33-ZrA/AudioSpaceById', {
      'variables': jsonEncode({'id': id, 'isMetatagsQuery': false, 'withReplays': true, 'withListeners': true}),
      'features': jsonEncode(_spaceFeatures),
    });
    final response = await _twitterApi.client.get(uri);
    return Space.fromGraphql(jsonDecode(response.body) as Map<String, dynamic>) ?? (throw NotFoundException());
  }

  static Future<String> getSpacePlaylist(String mediaKey) async {
    final source = (await getBroadcastDetails(mediaKey))['source'];
    return source?['noRedirectPlaybackUrl'] as String? ?? source?['location'] as String? ?? (throw NotFoundException());
  }
}

class TweetWithCard extends Tweet {
  String? noteText;
  Entities? noteEntities;
  Map<String, dynamic>? card;
  String? conversationIdStr;
  TweetWithCard? quotedStatusWithCard;
  TweetWithCard? retweetedStatusWithCard;
  bool? isTombstone;
  TweetWithCard? birdwatchQuotedStatus; // Community notes
  Article? article;
  int? viewCount;
  bool isSubscriberPreview = false;
  String? communityId;

  TweetWithCard();

  @override
  Map<String, dynamic> toJson() {
    var json = super.toJson();
    json['card'] = card;
    json['conversationIdStr'] = conversationIdStr;
    json['quotedStatusWithCard'] = quotedStatusWithCard?.toJson();
    json['retweetedStatusWithCard'] = retweetedStatusWithCard?.toJson();
    json['isTombstone'] = isTombstone;
    json['article'] = article?.toJson();
    json['viewCount'] = viewCount;
    json['noteText'] = noteText;
    json['noteEntities'] = noteEntities?.toJson();
    json['isSubscriberPreview'] = isSubscriberPreview;
    json['communityId'] = communityId;

    return json;
  }

  factory TweetWithCard.tombstone(dynamic e) {
    var tweetWithCard = TweetWithCard();
    tweetWithCard.idStr = '';
    tweetWithCard.isTombstone = true;
    final text = e['text'];
    tweetWithCard.text = (e['richText']?['text'] ?? (text is Map ? text['text'] : null) as String?)
            ?.replaceFirst(' Learn more', '') ??
        (e['reason'] == 'ExclusiveTweet' ? L10n.current.subscribers_only_post_of_author : null);

    return tweetWithCard;
  }

  factory TweetWithCard.fromJson(Map<String, dynamic> e) {
    var tweet = Tweet.fromJson(e);

    var tweetWithCard = TweetWithCard();
    tweetWithCard.card = e['card'];
    tweetWithCard.conversationIdStr = e['conversationIdStr'];
    tweetWithCard.createdAt = tweet.createdAt;
    tweetWithCard.entities = tweet.entities;
    tweetWithCard.displayTextRange = tweet.displayTextRange;
    tweetWithCard.extendedEntities = tweet.extendedEntities;
    tweetWithCard.favorited = tweet.favorited;
    tweetWithCard.favoriteCount = tweet.favoriteCount;
    tweetWithCard.fullText = tweet.fullText;
    tweetWithCard.idStr = tweet.idStr;
    tweetWithCard.inReplyToScreenName = tweet.inReplyToScreenName;
    tweetWithCard.inReplyToStatusIdStr = tweet.inReplyToStatusIdStr;
    tweetWithCard.inReplyToUserIdStr = tweet.inReplyToUserIdStr;
    tweetWithCard.isQuoteStatus = tweet.isQuoteStatus;
    tweetWithCard.isTombstone = e['isTombstone'];
    tweetWithCard.lang = tweet.lang;
    tweetWithCard.quoteCount = tweet.quoteCount;
    tweetWithCard.quotedStatusIdStr = tweet.quotedStatusIdStr;
    tweetWithCard.quotedStatusPermalink = tweet.quotedStatusPermalink;
    tweetWithCard.quotedStatusWithCard = e['quotedStatusWithCard'] == null
        ? null
        : TweetWithCard.fromJson(e['quotedStatusWithCard']);
    tweetWithCard.replyCount = tweet.replyCount;
    tweetWithCard.retweetCount = tweet.retweetCount;
    tweetWithCard.retweeted = tweet.retweeted;
    tweetWithCard.retweetedStatus = tweet.retweetedStatus;
    tweetWithCard.retweetedStatusWithCard = e['retweetedStatusWithCard'] == null
        ? null
        : TweetWithCard.fromJson(e['retweetedStatusWithCard']);
    tweetWithCard.viewCount = e['viewCount'];
    tweetWithCard.source = tweet.source;
    tweetWithCard.text = tweet.text;
    tweetWithCard.user = tweet.user;
    tweetWithCard.coordinates = tweet.coordinates;
    tweetWithCard.truncated = tweet.truncated;
    tweetWithCard.place = tweet.place;
    tweetWithCard.possiblySensitive = tweet.possiblySensitive;
    tweetWithCard.possiblySensitiveAppealable = tweet.possiblySensitiveAppealable;
    tweetWithCard.article = e['article'] == null ? null : Article.fromJson(e['article']);
    tweetWithCard.noteText = e['noteText'];
    tweetWithCard.noteEntities = e['noteEntities'] == null ? null : Entities.fromJson(e['noteEntities']);
    tweetWithCard.isSubscriberPreview = e['isSubscriberPreview'] as bool? ?? false;
    tweetWithCard.communityId = e['communityId'] as String?;

    return tweetWithCard;
  }

  factory TweetWithCard.fromGraphqlJson(Map<String, dynamic> result) {
    dynamic retweetedStatus;
    dynamic quotedStatus;
    dynamic user;

    final isSubscriberPreview = result['__typename'] == 'TweetPreviewDisplay';
    if (isSubscriberPreview && result['tweet'] is Map<String, dynamic>) {
      result = _withPreviewAsLegacy(result['tweet']);
    } else if (result['tweet'] != null) {
      result = result['tweet']!;
    }
    // X wraps some reposts too, so the reposted post is read after unwrapping
    final reposted = result['legacy']?['retweeted_status_result']?['result'];
    if (reposted is Map<String, dynamic>) {
      retweetedStatus = TweetWithCard.fromGraphqlJson(reposted);
    }

    if (result['quoted_status_result'] != null && result['quoted_status_result']['result'] != null) {
      // tweets that limit who can reply (TweetWithVisibilityResults) are wrapped in another layer
      var quotedTweetResult = result['quoted_status_result']['result']?['__typename'] == 'TweetWithVisibilityResults'
          ? result['quoted_status_result']['result']['tweet']
          : result['quoted_status_result']['result'];
      quotedStatus = TweetWithCard.fromGraphqlJson(quotedTweetResult);
    }

    var resCore = result['core']?['user_results']?['result'];
    if (resCore is Map<String, dynamic> && resCore['rest_id'] != null) {
      user = UserWithExtra.fromNonLegacyJson(resCore);
    }

    String? noteText;
    Entities? noteEntities;

    var noteResult = result['note_tweet']?['note_tweet_results']?['result'];
    if (noteResult != null) {
      noteText = noteResult['text'];
      noteEntities = Entities.fromJson(noteResult['entity_set']);
    }

    if (result['tombstone'] != null) {
      return TweetWithCard.tombstone(result['tombstone']!);
    }

    // Some results (suspended/unavailable/visibility-restricted tweets) carry no
    // `legacy` payload and no `tombstone`, so there is nothing to build from.
    if (result['legacy'] == null) {
      return TweetWithCard.tombstone(result);
    }

    var tweet = TweetWithCard.fromData(
        result['legacy'],
        noteText,
        noteEntities,
        user,
        retweetedStatus,
        quotedStatus,
        int.tryParse(result['views']?['count'] ?? ''));

    tweet.isSubscriberPreview = isSubscriberPreview;
    tweet.communityId = result['community_results']?['result']?['id_str'] as String?;

    if (tweet.card == null && result['card']?['legacy'] != null) {
      tweet.card = result['card']['legacy'];
      var bindingValuesList = tweet.card!['binding_values'] as List?;
      if (bindingValuesList != null) {
        var bindingValues = <String, dynamic>{};
        for (var elm in bindingValuesList) {
          bindingValues[elm['key'] as String] = elm['value'];
        }
        tweet.card!['binding_values'] = bindingValues;
      }
    }
    if (result['birdwatch_pivot']?['subtitle'] != null) {
      var birdwatchSubtitle = TweetWithCard.rearrangeBirdwatch(result['birdwatch_pivot']['subtitle']);
      tweet.birdwatchQuotedStatus = TweetWithCard.fromJson(birdwatchSubtitle);
    }

    final article = result['article']?["article_results"]?["result"] ?? result['article']?['article'];

    if (article != null) {
      tweet.article = Article.fromGraphqlJson(
        article,
        tweet.idStr ?? "",
        tweet.user?.screenName ?? "",
      );
    }

    return tweet;
  }

  // The link X cut at the end of a subscriber-only preview: X sends no entity for it, so it has no display URL to show
  static final _cutLinkAtEnd = RegExp(r'(?:^|\s+|(?<=\())ht(?:tps?(?::/{0,2}\S*)?|tp?)?…$');

  static Map<String, dynamic> _withPreviewAsLegacy(Map<String, dynamic> preview) {
    final text = (preview['text'] as String? ?? '').replaceFirst(_cutLinkAtEnd, '…');
    final id = preview['rest_id'] as String?;
    return {
      ...preview,
      'views': preview['view_count'],
      'legacy': {
        'id_str': id,
        'conversation_id_str': id,
        'user_id_str': preview['core']?['user_results']?['result']?['rest_id'],
        'full_text': text,
        'display_text_range': [0, text.runes.length],
        'entities': preview['entities'],
        'created_at': preview['created_at'],
        'favorite_count': preview['favorite_count'],
        'quote_count': preview['quote_count'],
        'reply_count': preview['reply_count'],
        'retweet_count': preview['retweet_count'],
        'in_reply_to_status_id_str': preview['reply_to_results']?['rest_id'],
      },
    };
  }

  static Map<String, dynamic> rearrangeBirdwatch(Map<String, dynamic> birdwatch) {
    final text = birdwatch['text'] as String? ?? '';
    final entities = List<Map<String, dynamic>>.from(birdwatch['entities'] as List? ?? const []);
    return {
      'text': text,
      'display_text_range': [0, text.length - 1],
      'entities': {
        'urls': entities.where((e) => e['ref']?['url'] is String).map((e) => _birdwatchUrl(text, e)).toList(),
        'hashtags': entities.where((e) => e['ref']?['type'] == 'TimelineRichTextHashtag').map(_birdwatchHashtag).toList(),
      },
    };
  }

  static Map<String, dynamic> _birdwatchUrl(String text, Map<String, dynamic> entity) {
    final url = entity['ref']['url'] as String;
    return {
      'display_url': text.substring(entity['fromIndex'] as int, entity['toIndex'] as int),
      'expanded_url': url,
      'url': url,
      'indices': [entity['fromIndex'], entity['toIndex']],
    };
  }

  static Map<String, dynamic> _birdwatchHashtag(Map<String, dynamic> entity) => {
        'text': entity['ref']['text'],
        'indices': [entity['fromIndex'], entity['toIndex']],
      };

  factory TweetWithCard.fromCardJson(Map<String, dynamic> tweets, Map<String, dynamic> users, Map<String, dynamic> e) {
    var user = e['user_id_str'] == null ? null : UserWithExtra.fromJson(users[e['user_id_str']]);

    var retweetedStatus = e['retweeted_status_id_str'] == null
        ? null
        : TweetWithCard.fromCardJson(tweets, users, tweets[e['retweeted_status_id_str']]);

    // Some quotes aren't returned, even though we're given their ID, so double check and don't fail with a null value
    TweetWithCard? quotedStatus;
    var quoteId = e['quoted_status_id_str'];
    if (quoteId != null && tweets[quoteId] != null) {
      quotedStatus = TweetWithCard.fromCardJson(tweets, users, tweets[quoteId]);
    }

    return TweetWithCard.fromData(e, null, null, user, retweetedStatus, quotedStatus, null);
  }

  factory TweetWithCard.fromData(
    Map<String, dynamic> e,
    String? noteText,
    Entities? noteEntities,
    UserWithExtra? user,
    TweetWithCard? retweetedStatus,
    TweetWithCard? quotedStatus,
    int? tweetViewCount,
  ) {
    TweetWithCard tweet = TweetWithCard();
    tweet.card = e['card'];
    tweet.conversationIdStr = e['conversation_id_str'];
    tweet.createdAt = convertTwitterDateTime(e['created_at']);
    tweet.entities = e['entities'] == null ? null : Entities.fromJson(e['entities']);
    tweet.extendedEntities = e['extended_entities'] == null ? null : Entities.fromJson(e['extended_entities']);
    tweet.favorited = e['favorited'] as bool?;
    tweet.favoriteCount = e['favorite_count'] as int?;
    tweet.viewCount = tweetViewCount;
    tweet.fullText = e['full_text'] as String?;
    tweet.idStr = e['id_str'] as String?;
    tweet.inReplyToScreenName = e['in_reply_to_screen_name'] as String?;
    tweet.inReplyToStatusIdStr = e['in_reply_to_status_id_str'] as String?;
    tweet.inReplyToUserIdStr = e['in_reply_to_user_id_str'] as String?;
    tweet.isQuoteStatus = e['is_quote_status'] as bool?;
    tweet.isTombstone = e['is_tombstone'] as bool?;
    tweet.lang = e['lang'] as String?;
    tweet.possiblySensitive = e['possibly_sensitive'] as bool?;
    tweet.quoteCount = e['quote_count'] as int?;
    tweet.quotedStatusIdStr = e['quoted_status_id_str'] as String?;
    tweet.quotedStatusPermalink = e['quoted_status_permalink'] == null
        ? null
        : QuotedStatusPermalink.fromJson(e['quoted_status_permalink']);
    tweet.replyCount = e['reply_count'] as int?;
    tweet.retweetCount = e['retweet_count'] as int?;
    tweet.retweeted = e['retweeted'] as bool?;
    tweet.source = e['source'] as String?;
    tweet.text = e['text'] ?? e['full_text'] as String?;
    tweet.user = user;

    if (tweet.user != null) {
      tweet.user!.idStr = e['user_id_str'];
    }

    tweet.retweetedStatus = retweetedStatus;
    tweet.retweetedStatusWithCard = retweetedStatus;
    tweet.quotedStatus = quotedStatus;
    tweet.quotedStatusWithCard = quotedStatus;

    tweet.displayTextRange = (e['display_text_range'] as List<dynamic>?)?.map((e) => e as int).toList();

    // TODO
    tweet.coordinates = null;
    tweet.truncated = null;
    tweet.place = null;
    tweet.possiblySensitiveAppealable = null;

    // notes are a new kind of tweets that can be longer, compared to old ones now marked as "legacy" but still used
    tweet.noteText = noteText;
    tweet.noteEntities = noteEntities;

    return tweet;
  }

  static Entities copyEntities(Entities src, Entities trg) {
    if (src.media != null) {
      trg.media = src.media;
    }
    if (src.urls != null) {
      trg.urls = src.urls;
    }
    if (src.userMentions != null) {
      trg.userMentions = src.userMentions;
    }
    if (src.hashtags != null) {
      trg.hashtags = src.hashtags;
    }
    if (src.symbols != null) {
      trg.symbols = src.symbols;
    }
    if (src.polls != null) {
      trg.polls = src.polls;
    }
    return trg;
  }
}

class TweetChain {
  final String id;
  final List<TweetWithCard> tweets;
  final bool isPinned;

  TweetChain({required this.id, required this.tweets, required this.isPinned});

  factory TweetChain.fromJson(Map<String, dynamic> e) {
    var tweets = List.from(e['tweets']).map((e) => TweetWithCard.fromJson(e)).toList();

    return TweetChain(id: e['id'], tweets: tweets, isPinned: e['isPinned']);
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'tweets': tweets.map((e) => e.toJson()).toList(), 'isPinned': isPinned};
  }
}

class Follows {
  final String? cursorBottom;
  final String? cursorTop;
  final List<UserWithExtra> users;

  Follows({required this.cursorBottom, required this.cursorTop, required this.users});
}

class TweetStatus {
  // final TweetChain after;
  // final TweetChain before;
  final String? cursorBottom;
  final String? cursorTop;
  final List<TweetChain> chains;

  /// What X reported wrong along with the tweets it still sent
  final XApiError? error;

  TweetStatus({required this.chains, required this.cursorBottom, required this.cursorTop, this.error});

  TweetStatus withError(XApiError? error) =>
      TweetStatus(chains: chains, cursorBottom: cursorBottom, cursorTop: cursorTop, error: error);
}

class TwitterError {
  final String uri;
  final int code;
  final String message;

  TwitterError({required this.uri, required this.code, required this.message});

  @override
  String toString() {
    return 'TwitterError{code: $code, message: $message, url: $uri}';
  }
}

class SearchHasNoTimelineException {
  final String? query;

  SearchHasNoTimelineException(this.query);

  @override
  String toString() {
    return 'The search has no timeline {query: $query}';
  }
}

class UnknownTimelineItemType with SyntheticException implements Exception {
  final String type;
  final String entryId;

  UnknownTimelineItemType(this.type, this.entryId);

  @override
  String toString() {
    return 'Unknown timeline item type: {type: $type, entryId: $entryId}';
  }
}

/// A tab of posts on a community page.
enum CommunityRanking {
  top('Relevance'),
  latest('Recency');

  const CommunityRanking(this.rankingMode);

  final String rankingMode;
}
