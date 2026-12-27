import 'package:flutter_triple/flutter_triple.dart';

/// Id of the main feed showing Following.
const followingFeedId = '-1';

/// Id of the main feed showing For you, which X makes itself.
const String? forYouFeedId = null;

/// The feed on screen: [followingFeedId], the id of a group, or null when no feed is on screen. Its `mainFeed` is the
/// one the home page shows, on screen or not: [followingFeedId], [forYouFeedId] or the id of a group.
class ShownFeedId extends Store<({String? id, String? mainFeed})> {
  String? _homePage;
  final List<({Object token, String id})> _openedGroups = [];

  ShownFeedId({String? mainFeed = followingFeedId}) : super((id: null, mainFeed: mainFeed));

  String? get id => state.id;

  /// Sets the page of the home screen on screen, by its id.
  void showHomePage(String pageId) {
    _homePage = pageId;
    _publish(state.mainFeed);
  }

  /// Sets the feed the home page shows: [followingFeedId], [forYouFeedId] or the id of a group.
  void showInMainFeed(String? id) => _publish(id);

  /// Puts a group opened over the home screen on screen, until [closeGroup] gets the token it returns.
  Object openGroup(String id) {
    final token = Object();
    _openedGroups.add((token: token, id: id));
    _publish(state.mainFeed);
    return token;
  }

  void closeGroup(Object token) {
    _openedGroups.removeWhere((group) => group.token == token);
    _publish(state.mainFeed);
  }

  void _publish(String? mainFeed) =>
      update((id: _openedGroups.lastOrNull?.id ?? _homeFeedId(mainFeed), mainFeed: mainFeed));

  /// The feed the page of the home screen shows, if it shows one.
  String? _homeFeedId(String? mainFeed) => switch (_homePage) {
    'feed' => mainFeed,
    final page? when page.startsWith('group-') => page.substring('group-'.length),
    _ => null,
  };
}
