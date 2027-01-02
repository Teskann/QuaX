import 'package:material_ui/material_ui.dart';

const optionDisableAnimations = 'accessibility.disable_animations';
const optionTextScaleFactor = 'accessibility.text_scale_factor';

const optionDisableScreenshots = 'disable_screenshots';

const optionHomePages = 'home.pages';
const optionHomeInitialTab = 'home.initial_tab';
const optionHomeDefaultFeedTab = 'home.default_feed_tab';

const optionImageQuality = 'media.size';
const optionMediaVideoQuality = 'media.video_quality';
const optionMediaDisableAutoload = 'media.disable_autoload';
const optionMediaQualitySplitMigrated = 'media.quality_split_migrated';
const optionMediaGridColumns = 'media.grid_columns';
const optionMediaDefaultMute = 'media.mute';
const optionMediaDefaultLoop = 'media.loop';
const optionMediaDefaultAutoPlay = 'media.auto_play';
const optionMediaBackgroundPlayback = 'media.allow_background_play';
const optionMediaAllowBackgroundPlayOtherApps = 'media.allow_background_play.other_apps';
const optionMediaVideoPrefetchSeconds = 'media.video_prefetch_seconds';

const optionDownloadType = 'download.type';
const optionDownloadPath = 'download.path';

const optionDownloadTypeDirectory = 'directory';
const optionDownloadTypeAsk = 'ask';

const optionLocale = 'locale';
const optionLocaleDefault = 'system';

const optionShouldCheckForUpdates = 'should_check_for_updates';
const optionConfirmClose = 'confirm_close';
const optionOpenLinksInEmbeddedBrowser = 'open_links_in_embedded_browser';
const optionShareBaseUrl = 'share_base_url';
const optionDiscordPopupDismissed = 'discord_popup.dismissed';
const optionOnboardingDone = 'onboarding.done';

const optionDisableWarningsForUnrelatedPostsInFeed = 'disable_warnings_for_unrelated_posts_in_feed';
const optionKeepFeedOffset = 'keep_feed_offset';
const optionFeedAutoRefreshMinutes = 'feed.auto_refresh_minutes';

const optionNewGroupsIncludeReplies = 'new_groups.include_replies';
const optionNewGroupsIncludeRetweets = 'new_groups.include_retweets';
const newGroupsPrefDefaults = <String, bool>{
  optionNewGroupsIncludeReplies: true,
  optionNewGroupsIncludeRetweets: true,
};

const alwaysShowFullTweetContents = 'always_show_full_tweet_contents';

const optionSubscriptionOrderByAscending = 'subscription.order_by.ascending';
const optionSubscriptionOrderCustom = 'subscription.order_by.custom';
const optionSubscriptionOrderCustomKeys = 'subscription.order_by.custom_keys';
const optionSubscriptionGroupsCollapsed = 'subscription_groups.collapsed';
const optionSubscriptionOrderByField = 'subscription.order_by.field';

const subscriptionPrefDefaults = <String, Object>{
  optionSubscriptionOrderByAscending: true,
  optionSubscriptionOrderByField: 'name',
  optionSubscriptionOrderCustom: '',
  optionSubscriptionOrderCustomKeys: '[]',
  optionSubscriptionGroupsCollapsed: false,
};
const optionDefaultProfileTab = 'subscription.default_tab';

const optionThemeMode = 'theme.mode';
const optionThemeColor = 'theme.color';
const optionThemeTrueBlack = 'theme.true_black';
const optionShowNavigationLabels = 'theme.show_navigation_labels';
const optionShowFullLinks = 'option.show_full_links';
const optionUseAbsoluteTimestamp = "option.absolute_timestamp";

const twitterBlue = Color(0xFF1D9BF0);

/// The accent colors to pick from. All but white are as light as [twitterBlue], so that white text reads the same on them.
enum AccentColor {
  blue(twitterBlue),
  green(Color(0xFF06AB58)),
  turquoise(Color(0xFF0AA6A0)),
  indigo(Color(0xFF7B8BFF)),
  violet(Color(0xFFB377FF)),
  pink(Color(0xFFF75CA3)),
  red(Color(0xFFFF5E5B)),
  orange(Color(0xFFF26E04)),
  yellow(Color(0xFFBC8E09)),
  white(Colors.white);

  const AccentColor(this.color);

  final Color color;

  /// The color saved under [name], or the default one.
  static AccentColor named(String? name) => values.asNameMap()[name] ?? blue;
}

const optionTweetsHideSensitive = 'tweets.hide_sensitive';
const optionTweetActions = 'tweets.actions';

const optionSavedShowAllTab = 'saved.show_all_tab';
const optionSavedShowUnfiledTab = 'saved.show_unfiled_tab';
const optionSavedShowFavoritesTab = 'saved.show_favorites_tab';
const optionSavedTabOrder = 'saved.tab_order';
const optionSavedOrder = 'saved.order';
const optionSavedFolderHintShown = 'saved.folder_hint_shown';
const optionLikedFirstToastShown = 'saved.liked_first_toast_shown';

const optionUserTrendsLocations = 'trends.locations';

const optionNonConfirmationBiasMode = 'other.improve_non_confirmation_bias';

const String bearerToken =
    "Bearer AAAAAAAAAAAAAAAAAAAAANRILgAAAAAAnNwIzUejRCOuH5E6I8xnZz4puTs%3D1Zv7ttfk8LF81IUq16cHjhLTvJu4FA33AGWWjCpTnA";

const String mockXServer = String.fromEnvironment('QUAX_MOCK_X');

// Rate-limit window assumed when a 429 comes without the x-rate-limit-reset header.
const Duration rateLimitFallback = Duration(minutes: 15);

const int maxSearchesPer15min = 50;  // X limit, read from response headers
const int subscriptionsPerSearch = 16;
// Assume feed is refreshed every 5 min in a normal usage
const int maxSubscriptionsPerAccount = (maxSearchesPer15min - 2) ~/ 3 * subscriptionsPerSearch;

const routeHome = '/';
const routeCommunity = '/community';
const routeList = '/list';
const routeSpace = '/space';
const routeGroup = '/group';
const routeProfile = '/profile';
const routeSearch = '/search';
const routeSavedFolders = '/saved/folders';
const routeSettings = '/settings';
const routeSettingsExport = '/settings/export';
const routeSettingsHome = '/settings/home';
const routeStatus = '/status';

const discordInviteUrl = 'https://discord.gg/K7UHuywPWD';
const suspensionAppealUrl = 'https://help.x.com/forms/account-access/appeals';
const issuesUrl = 'https://github.com/teskann/quax/issues';
// The issue where users report their suspensions
const suspensionIssueUrl = '$issuesUrl/422';
const quaxIcon = 'assets/icon.png';
