import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math' show Random;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_portal/flutter_portal.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/regulated_fetch.dart';

import 'package:quax/constants.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/image_skeleton.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:quax/community/community_screen.dart';
import 'package:quax/lists/x_list_screen.dart';
import 'package:quax/space/space_screen.dart';
import 'package:quax/tweet/tweet_actions.dart';
import 'package:quax/tweet/video_controller_pool.dart';
import 'package:quax/tweet/video_player_budget.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunks_changed.dart';
import 'package:quax/group/feed_source.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/group/group_screen.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/home/_feed.dart';
import 'package:quax/home/home_model.dart';
import 'package:quax/home/home_screen.dart';
import 'package:quax/import_data_model.dart';
import 'package:quax/onboarding/onboarding_screen.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/release_notes/release_notes_model.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_folders_screen.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/search/search.dart';
import 'package:quax/search/search_model.dart';
import 'package:quax/settings/_home.dart';
import 'package:quax/settings/settings.dart';
import 'package:quax/settings/settings_export_screen.dart';
import 'package:quax/status.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:quax/trends/trends_model.dart';
import 'package:quax/tweet/_video.dart';
import 'package:quax/ui/discord_popup.dart';
import 'package:quax/ui/back_interceptors.dart';
import 'package:quax/ui/confirm.dart';
import 'package:quax/ui/errors.dart';
import 'package:logging/logging.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/utils/urls.dart';
import 'package:quax/utils/math_font.dart';
import 'package:secure_content/secure_content.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:app_links/app_links.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Whether the release tagged [tag] is newer than the [installed] version.
bool isUpdate(String tag, {required String installed}) =>
    Version.parse(tag.replaceFirst('v', '')) > Version.parse(installed);

Future<void> checkForUpdates(BuildContext context) async {
  Logger.root.info('Checking for updates');

  PackageInfo packageInfo = await PackageInfo.fromPlatform();
  final client = HttpClient();
  client.userAgent = 'QuaX/${packageInfo.version}';

  final request = await client.getUrl(Uri.parse("https://api.github.com/repos/teskann/quax/releases/latest"));
  final response = await request.close();

  if (response.statusCode == 200) {
    final contentAsString = await utf8.decodeStream(response);
    final Map<dynamic, dynamic> map = json.decode(contentAsString);
    if (map["tag_name"] != null) {
      if (isUpdate(map["tag_name"], installed: packageInfo.version)) {
        if (!context.mounted) {
          return;
        }

        await showDialog(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              title: Text(L10n.of(context).an_update_for_fritter_is_available),
              content: Text(L10n.of(context).view_version_on_github(map["tag_name"])),
              actions: [
                TextButton(
                  child: Text(L10n.of(context).dismiss),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                TextButton(
                  child: Text(L10n.of(context).view_on_github),
                  onPressed: () async {
                    await openUri(context, map['html_url']);
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              ],
            );
          },
        );
      } else if (map['html_url'].isEmpty) {
        Logger.root.severe('Unable to check for updates');
      }
    }
  }
}

class UnableToCheckForUpdatesException {
  final String body;

  UnableToCheckForUpdatesException(this.body);

  @override
  String toString() {
    return 'Unable to check for updates: {body: $body}';
  }
}

void setTimeagoLocales() {
  timeago.setLocaleMessages('ar', timeago.ArMessages());
  timeago.setLocaleMessages('az', timeago.AzMessages());
  timeago.setLocaleMessages('ca', timeago.CaMessages());
  timeago.setLocaleMessages('cs', timeago.CsMessages());
  timeago.setLocaleMessages('da', timeago.DaMessages());
  timeago.setLocaleMessages('de', timeago.DeMessages());
  timeago.setLocaleMessages('dv', timeago.DvMessages());
  timeago.setLocaleMessages('en', timeago.EnMessages());
  timeago.setLocaleMessages('es', timeago.EsMessages());
  timeago.setLocaleMessages('fa', timeago.FaMessages());
  timeago.setLocaleMessages('fr', timeago.FrMessages());
  timeago.setLocaleMessages('gr', timeago.GrMessages());
  timeago.setLocaleMessages('he', timeago.HeMessages());
  timeago.setLocaleMessages('he', timeago.HeMessages());
  timeago.setLocaleMessages('hi', timeago.HiMessages());
  timeago.setLocaleMessages('id', timeago.IdMessages());
  timeago.setLocaleMessages('it', timeago.ItMessages());
  timeago.setLocaleMessages('ja', timeago.JaMessages());
  timeago.setLocaleMessages('km', timeago.KmMessages());
  timeago.setLocaleMessages('ko', timeago.KoMessages());
  timeago.setLocaleMessages('ku', timeago.KuMessages());
  timeago.setLocaleMessages('mn', timeago.MnMessages());
  timeago.setLocaleMessages('ms_MY', timeago.MsMyMessages());
  timeago.setLocaleMessages('nb_NO', timeago.NbNoMessages());
  timeago.setLocaleMessages('nl', timeago.NlMessages());
  timeago.setLocaleMessages('nn_NO', timeago.NnNoMessages());
  timeago.setLocaleMessages('pl', timeago.PlMessages());
  timeago.setLocaleMessages('pt_BR', timeago.PtBrMessages());
  timeago.setLocaleMessages('ro', timeago.RoMessages());
  timeago.setLocaleMessages('ru', timeago.RuMessages());
  timeago.setLocaleMessages('sv', timeago.SvMessages());
  timeago.setLocaleMessages('ta', timeago.TaMessages());
  timeago.setLocaleMessages('th', timeago.ThMessages());
  timeago.setLocaleMessages('tr', timeago.TrMessages());
  timeago.setLocaleMessages('uk', timeago.UkMessages());
  timeago.setLocaleMessages('vi', timeago.ViMessages());
  timeago.setLocaleMessages('zh_CN', timeago.ZhCnMessages());
  timeago.setLocaleMessages('zh', timeago.ZhMessages());
}

// One-time split of the former single "media size" pref into separate image and
// video quality settings, plus a data-saver toggle for its old "disabled" value.
Future<void> _migrateMediaQualityPrefs(BasePrefService prefs) async {
  if (prefs.get<bool>(optionMediaQualitySplitMigrated) ?? false) {
    return;
  }

  final previous = prefs.get<String>(optionImageQuality);
  final disabled = previous == 'disabled';
  // The old "disabled" value carried no real quality, so fall back to Maximum.
  final quality = disabled ? 'large' : (previous ?? 'medium');

  await prefs.set(optionMediaDisableAutoload, disabled);
  await prefs.set(optionImageQuality, quality);
  await prefs.set(optionMediaVideoQuality, quality);
  await prefs.set(optionMediaQualitySplitMigrated, true);
}

// Runs before _decideOnboarding: a stored onboarding means an install upgraded from the fixed bar.
Future<void> _migrateTweetActionsPrefs(BasePrefService prefs) async {
  if ((prefs.get<String>(optionTweetActions) ?? '').isNotEmpty) {
    return;
  }

  final upgrading = prefs.get<bool>(optionOnboardingDone) != null;
  await prefs.set(optionTweetActions, initialTweetActions(upgrading: upgrading).encode());
}

// Decided on the first launch only, so that a newcomer who logs in, then leaves, gets the onboarding back
Future<void> _decideOnboarding(BasePrefService prefs, SubscriptionsModel subscriptionsModel) async {
  if (prefs.get<bool>(optionOnboardingDone) != null) {
    return;
  }
  final setUp = subscriptionsModel.state.isNotEmpty || (await getAccounts()).isNotEmpty;
  await prefs.set(optionOnboardingDone, setUp);
}

BackgroundRefreshModel _backgroundRefresh(
  FeedCache feedCache,
  ShownFeedId shownFeedId,
  SubscriptionsModel subscriptionsModel,
) {
  return BackgroundRefreshModel(
    cache: feedCache,
    fetch: RegulatedFetch.instance,
    accounts: () => mockXServer.isEmpty ? knownAccounts : [mockAccount],
    accountsChanged: accountsChanged,
    feeds: () async => readFeedChunks(await Repository.readOnly()),
    shownFeed: shownFeedId,
    onAuthors: (authors) => unawaited(subscriptionsModel.refreshSubscriptions(authors)),
    random: Random(),
  );
}

Future<void> main() async {
  Logger.root.onRecord.listen((event) async {
    log(event.message, error: event.error, stackTrace: event.stackTrace);
  });

  if (Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  WidgetsFlutterBinding.ensureInitialized();
  registerMathFontLicense();
  useSkeletonsForImages();

  setTimeagoLocales();

  final prefService = await PrefServiceShared.init(prefix: 'pref_', defaults: {
    optionConfirmClose: true,
    optionDisableAnimations: false,
    optionTextScaleFactor: 1.1,
    optionDisableScreenshots: false,
    optionDownloadPath: '',
    optionDownloadType: optionDownloadTypeAsk,
    optionHomePages: defaultHomePages.map((e) => e.id).toList(),
    optionLocale: optionLocaleDefault,
    optionHomeInitialTab: 'feed',
    optionHomeDefaultFeedTab: feedTabs[0].id.name,
    optionImageQuality: 'medium',
    optionMediaVideoQuality: 'medium',
    optionMediaDisableAutoload: false,
    optionMediaQualitySplitMigrated: false,
    optionMediaGridColumns: 3,
    optionMediaDefaultMute: true,
    optionMediaDefaultLoop: false,
    optionMediaDefaultAutoPlay: false,
    optionMediaBackgroundPlayback: true,
    optionMediaAllowBackgroundPlayOtherApps: false,
    optionMediaVideoPrefetchSeconds: 0,
    optionNonConfirmationBiasMode: false,
    optionShouldCheckForUpdates: true,
    optionOpenLinksInEmbeddedBrowser: false,
    optionDiscordPopupDismissed: false,
    optionDisableWarningsForUnrelatedPostsInFeed: false,
    optionKeepFeedOffset: false,
    alwaysShowFullTweetContents: false,
    ...subscriptionPrefDefaults,
    optionThemeMode: 'system',
    optionThemeColor: 'accent',
    optionThemeTrueBlack: false,
    optionThemeTrueBlackTweetCards: false,
    optionShowNavigationLabels: false,
    optionTweetsHideSensitive: true,
    optionTweetActions: '',
    optionSavedShowAllTab: true,
    optionSavedShowUnfiledTab: true,
    optionSavedShowFavoritesTab: true,
    optionSavedTabOrder: '',
    optionSavedFolderHintShown: false,
    optionLikedFirstToastShown: false,
    optionUseAbsoluteTimestamp: false,
    optionDefaultProfileTab: profileTabs[0].id.name,
    optionUserTrendsLocations: jsonEncode({
      'active': {'name': 'Worldwide', 'woeid': 1},
      'locations': [
        {'name': 'Worldwide', 'woeid': 1}
      ]
    }),
  });

  await _migrateMediaQualityPrefs(prefService);
  await _migrateTweetActionsPrefs(prefService);

  try {
    // Run the migrations early, so models work. We also do this later on so we can display errors to the user
    try {
      await Repository().migrate();
    } catch (_) {
      // Ignore, as we'll catch it later instead
    }

    var importDataModel = ImportDataModel();

    var groupsModel = GroupsModel();
    var groupMembershipsModel = GroupMembershipsModel(groupsModel);
    // The memberships reload with the groups
    await groupsModel.reloadGroups();

    var homeModel = HomeModel(prefService, groupsModel);
    await homeModel.loadPages();

    var subscriptionsModel = SubscriptionsModel(prefService, groupsModel);
    await subscriptionsModel.reloadSubscriptions();
    final feedCache = FeedCache(Repository.writable);
    FeedChunksChanged.changes.listen((_) => feedCache.purgeOrphans());
    unawaited(feedCache.purgeOrphans());
    final defaultTab = feedTabFromId(prefService.get<String>(optionHomeDefaultFeedTab));
    final shownFeedId = ShownFeedId(mainFeedShowsFollowing: defaultTab == FeedTab.following);
    final backgroundRefresh = _backgroundRefresh(feedCache, shownFeedId, subscriptionsModel);
    // Starts the loop once the accounts are read, without making the launch wait for them
    unawaited(
      getAccounts()
          .then((_) {}, onError: (Object error) => log('Could not read the accounts', error: error))
          .then((_) {
            final started = backgroundRefresh.start(WidgetsBinding.instance.lifecycleState);
            // Follows each change from now on, even those that come while the loop reads the feeds
            AppLifecycleListener(onStateChange: backgroundRefresh.lifecycleChanged);
            return started;
          }),
    );

    await _decideOnboarding(prefService, subscriptionsModel);

    var releaseNotesModel = ReleaseNotesModel((await PackageInfo.fromPlatform()).version);
    await releaseNotesModel.load();

    var trendLocationModel = UserTrendLocationModel(prefService);

    var videoPlayerBudget = await loadVideoPlayerBudget();

    // Every touch of the screen tells the background refresh that someone is reading
    runApp(Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => backgroundRefresh.userActive(),
      child: PrefService(
        service: prefService,
        child: MultiProvider(
          providers: [
            Provider(create: (context) => groupsModel),
            Provider(create: (context) => feedCache),
            Provider(create: (context) => shownFeedId),
            Provider(create: (context) => backgroundRefresh),
            Provider(create: (context) => groupMembershipsModel),
            Provider(create: (context) => BackInterceptors()),
            Provider(create: (context) => releaseNotesModel),
            Provider(create: (context) => VideoControllerPool(maxSize: videoPlayerBudget)),
            Provider(create: (context) => homeModel),
            ChangeNotifierProvider(create: (context) => importDataModel),
            Provider(create: (context) => subscriptionsModel),
            Provider(create: (context) => SavedTweetModel()),
            Provider(create: (context) => SavedTweetFolderModel()),
            Provider(create: (context) => LikedTweetModel()),
            Provider(create: (context) => SearchUsersModel()),
            Provider(create: (context) => trendLocationModel),
            Provider(create: (context) => TrendLocationsModel()),
            Provider(create: (context) => TrendsModel(trendLocationModel)),
            ChangeNotifierProvider(create: (_) => VideoContextState(prefService.get(optionMediaDefaultMute))),
          ],
          child: FritterApp(onboarding: !prefService.get<bool>(optionOnboardingDone)!),
        ))));
  } catch (e, stackTrace) {
    log('Unable to start Fritter', error: e, stackTrace: stackTrace);
  }
}

class FritterApp extends StatefulWidget {
  /// Whether the app opens on the onboarding, which then replaces the dialogs shown at launch
  final bool onboarding;

  const FritterApp({super.key, required this.onboarding});

  @override
  State<FritterApp> createState() => _FritterAppState();
}

class _FritterAppState extends State<FritterApp> {
  static final log = Logger('_MyAppState');

  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>(); // NEW: Navigator key

  String _themeMode = 'system';
  String _themeColor = 'accent';
  bool _disableAnimations = false;
  bool _trueBlack = true;
  bool _checkUpdates = false;
  bool _updateDialogShown = false;
  bool _discordDialogShown = false;
  bool _isSecure = false;
  double _textScaleFactor = 1.0;
  Locale? _locale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    var prefService = PrefService.of(context);

    void setLocale(String? locale) {
      if (locale == null || locale == optionLocaleDefault) {
        _locale = null;
      } else {
        var splitLocale = locale.split(RegExp(r'[-_]'));
        if (splitLocale.length == 1) {
          _locale = Locale(splitLocale[0]);
        } else {
          if (splitLocale[1].length == 4) {
            // 4 characters -> unicode_script_subtag
            _locale = Locale.fromSubtags(languageCode: splitLocale[0], scriptCode: splitLocale[1]);
          } else {
            // Other than 4 characters -> unicode_region_subtag (country)
            _locale = Locale(splitLocale[0], splitLocale[1]);
          }
        }
      }
    }

    // Set any already-enabled preferences
    setState(() {
      setLocale(prefService.get<String>(optionLocale));
      _themeMode = prefService.get(optionThemeMode);
      _themeColor = prefService.get(optionThemeColor);
      _trueBlack = prefService.get(optionThemeTrueBlack);
      _disableAnimations = prefService.get(optionDisableAnimations);
      _checkUpdates = prefService.get(optionShouldCheckForUpdates);
      _isSecure = prefService.get(optionDisableScreenshots);
      _textScaleFactor = prefService.get(optionTextScaleFactor);
    });

    prefService.addKeyListener(optionShouldCheckForUpdates, () {
      setState(() {});
    });

    prefService.addKeyListener(optionLocale, () {
      setState(() {
        setLocale(prefService.get<String>(optionLocale));
      });
    });

    // Whenever the "true black" preference is toggled, apply the toggle
    prefService.addKeyListener(optionThemeTrueBlack, () {
      setState(() {
        _trueBlack = prefService.get(optionThemeTrueBlack);
      });
    });

    prefService.addKeyListener(optionThemeMode, () {
      setState(() {
        _themeMode = prefService.get(optionThemeMode);
      });
    });

    prefService.addKeyListener(optionThemeColor, () {
      setState(() {
        _themeColor = prefService.get(optionThemeColor);
      });
    });

    prefService.addKeyListener(optionDisableScreenshots, () {
      setState(() {
        _isSecure = prefService.get(optionDisableScreenshots);
      });
    });

    prefService.addKeyListener(optionTextScaleFactor, () {
      setState(() {
        _textScaleFactor = prefService.get<double?>(optionTextScaleFactor) ?? 1.0;
      });
    });
  }

  PageTransitionsTheme get _pageTransitions =>
      _disableAnimations ? _noAnimationPageTransitionsTheme : _livePageTransitionsTheme;

  @override
  Widget build(BuildContext context) {
    ThemeMode themeMode;
    switch (_themeMode) {
      case 'dark':
        themeMode = ThemeMode.dark;
        break;
      case 'light':
        themeMode = ThemeMode.light;
        break;
      case 'system':
        themeMode = ThemeMode.system;
        break;
      default:
        log.warning('Unknown theme mode preference: $_themeMode');
        themeMode = ThemeMode.system;
        break;
    }

    final systemOverlayStyle = SystemUiOverlayStyle.dark.copyWith(systemNavigationBarColor: Colors.transparent);
    SystemChrome.setSystemUIOverlayStyle(systemOverlayStyle);
    final systemScaleFactor = MediaQuery.textScalerOf(context).scale(1.0);

    return MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(_textScaleFactor * systemScaleFactor),
        ),
        child: DynamicColorBuilder(builder: (lightDynamic, darkDynamic) {
          return Portal(
              child: MaterialApp(
                  navigatorKey: _navigatorKey,
                  localizationsDelegates: appLocalizationsDelegates,
                  supportedLocales: L10n.delegate.supportedLocales,
                  locale: _locale,
                  title: 'QuaX',
                  theme: ThemeData(
                    colorScheme: _themeColor == 'accent'
                        ? lightDynamic
                        : ColorScheme.fromSeed(
                            seedColor: themeColors[_themeColor]!
                                .harmonizeWith(lightDynamic?.primary ?? Colors.transparent),
                            brightness: Brightness.light),
                    pageTransitionsTheme: _pageTransitions,
                    fontFamilyFallback: appFontFamilyFallback,
                    useMaterial3: true,
                  ),
                  darkTheme: ThemeData(
                    // The colors of the phone come after the first frame, which would be light without this
                    brightness: Brightness.dark,
                    colorScheme: (_trueBlack == true
                        ? (_themeColor == 'accent'
                                ? darkDynamic
                                : ColorScheme.fromSeed(
                                    seedColor: themeColors[_themeColor]!
                                        .harmonizeWith(darkDynamic?.primary ?? Colors.transparent),
                                    brightness: Brightness.dark))
                            ?.copyWith(surface: Colors.black)
                        : (_themeColor == 'accent'
                            ? darkDynamic
                            : ColorScheme.fromSeed(
                                seedColor: themeColors[_themeColor]!
                                    .harmonizeWith(darkDynamic?.primary ?? Colors.transparent),
                                brightness: Brightness.dark))),
                    navigationBarTheme:
                        (_trueBlack == true ? NavigationBarThemeData(backgroundColor: Colors.black) : null),
                    scaffoldBackgroundColor: (_trueBlack == true ? Colors.black : null),
                    appBarTheme: (_trueBlack == true ? AppBarThemeData(backgroundColor: Colors.black) : null),
                    pageTransitionsTheme: _pageTransitions,
                    fontFamilyFallback: appFontFamilyFallback,
                    useMaterial3: true,
                  ),
                  themeMode: themeMode,
                  initialRoute: '/',
                  routes: {
                    routeHome: (context) => PrefService.of(context, listen: false).get<bool>(optionOnboardingDone)!
                        ? const DefaultPage()
                        : const OnboardingWizard(),
                    routeCommunity: (context) => const CommunityScreen(),
                    routeList: (context) => const XListScreen(),
                    routeSpace: (context) => const SpaceScreen(),
                    routeGroup: (context) => const GroupScreen(),
                    routeProfile: (context) => const ProfileScreen(),
                    routeSearch: (context) => const ResultsScreen(),
                    routeSavedFolders: (context) => const SavedFoldersScreen(),
                    routeSettings: (context) => const SettingsScreen(),
                    routeSettingsExport: (context) => const SettingsExportScreen(),
                    routeSettingsHome: (context) => const SettingsHomeFragment(),
                    routeStatus: (context) => const StatusScreen(),
                  },
                  builder: (context, child) {
                    if (widget.onboarding) {
                      _updateDialogShown = _discordDialogShown = true;
                    }

                    if (_checkUpdates && !_updateDialogShown) {
                      _updateDialogShown = true;
                      // Use navigatorKey's context for showDialog
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        checkForUpdates(_navigatorKey.currentContext!);
                      });
                    }

                    if (!_discordDialogShown) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _discordDialogShown = true;
                        checkForDiscord(_navigatorKey.currentContext!);
                      });
                    }

                    // Replace the default red screen of death with a slightly friendlier one
                    ErrorWidget.builder = (FlutterErrorDetails details) => FullPageErrorWidget(
                          error: details.exception,
                          stackTrace: details.stack,
                          prefix: (l10n) => l10n.something_broke_in_fritter,
                        );

                    // ignore: deprecated_member_use
                    return MaterialUiCompatibilityBridge(
                      child: SecureContentScope(
                        enabled: _isSecure,
                        // FLAG_SECURE already hides Recents; this cover would black out the app behind dialogs.
                        protectInAppSwitcher: false,
                        child: child ?? Container(),
                      ),
                    );
                  },
                ));
        }));
  }
}

class DefaultPage extends StatefulWidget {
  const DefaultPage({super.key});

  @override
  State<StatefulWidget> createState() => _DefaultPageState();
}

class _DefaultPageState extends State<DefaultPage> {
  Object? _migrationError;
  StackTrace? _migrationStackTrace;
  StreamSubscription<Uri>? _sub;

  void handleInitialLink(Uri link) async {
    final parsed = await parseUri(link);
    if (!mounted) {
      return;
    }
    switch (parsed) {
      case ProfileUriInfo(screenName: final screenName, profileTabIndex: final tab):
        Navigator.pushNamed(context, routeProfile,
            arguments: ProfileScreenArguments.fromScreenName(screenName, tab));
        return;
      case PostUriInfo(screenName: final screenName, id: final id, direct: final direct, photoNumber: final photoNumber):
        Navigator.pushNamed(context, routeStatus,
            arguments: StatusScreenArguments(
              id: id,
              username: screenName,
              initialMediaIndex: photoNumber == null || photoNumber < 1 ? 0 : photoNumber - 1,
              openMediaFullScreen: direct || photoNumber != null,
            ));
        return;
      case CommunityUriInfo(id: final id, about: final about):
        openCommunity(context, id, showAbout: about);
        return;
      case ListUriInfo(id: final id, members: final members):
        Navigator.pushNamed(context, routeList, arguments: XListScreenArguments(id, showMembers: members));
        return;
      case SpaceUriInfo(id: final id):
        openSpace(context, id);
        return;
      case UnknownResult():
        showDialog(
          context: context,
          builder: (BuildContext context) {
            return AlertDialog(
              icon: Icon(Icons.error),
              title: Text(L10n.of(context).unable_to_open_link),
              content: Text(L10n.of(context).unable_to_open_link_details),
              actions: [
                TextButton(
                  child: Text(L10n.of(context).report),
                  onPressed:  () => openUri(context, issuesUrl),
                ),
                TextButton(
                  child: Text(L10n.of(context).open_in_browser),
                  onPressed: () {
                    openInDefaultBrowser(link.toString());
                    if(context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              ],
            );
          },
        );

        return;
    }
  }

  @override
  void initState() {
    super.initState();

    // Run the database migrations
    Repository().migrate().catchError((e, s) {
      setState(() {
        _migrationError = e;
        _migrationStackTrace = s;
      });
      return e;
    });

    final appLinks = AppLinks();

    // Attach a listener to the stream
    _sub = appLinks.uriLinkStream.listen((link) => handleInitialLink(link), onError: (err) {
      // TODO: Handle exception by warning the user their action did not succeed
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_migrationError != null || _migrationStackTrace != null) {
      return ScaffoldErrorWidget(
          error: _migrationError,
          stackTrace: _migrationStackTrace,
          prefix: (l10n) => l10n.unable_to_run_the_database_migrations);
    }

    return const BackInterceptorsScope(onBackNotUsed: _closeApp, child: HomeScreen());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

/// The default transitions of Android, but drawing the page that opens rather than a still picture of it, which would
/// freeze its skeletons.
const _livePageTransitionsTheme = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: PredictiveBackPageTransitionsBuilder(allowSnapshotting: false),
  },
);

const _noAnimationPageTransitionsTheme = PageTransitionsTheme(
  builders: {
    TargetPlatform.android: NoAnimationPageTransitionsBuilder(),
  },
);

class NoAnimationPageTransitionsBuilder extends PageTransitionsBuilder {
  const NoAnimationPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // No animation, simply return the child
    return child;
  }
}

Future<void> _closeApp(BuildContext context) async {
  final confirmed = !PrefService.of(context).get(optionConfirmClose) ||
      await confirm(context,
          title: L10n.current.are_you_sure,
          content: L10n.current.confirm_close_fritter,
          cancelLabel: L10n.current.no,
          confirmLabel: L10n.current.yes);
  if (confirmed && context.mounted) {
    SystemNavigator.pop();
  }
}
