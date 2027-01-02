import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_triple/flutter_triple.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/account_selector.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/regulated_fetch.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunk_page.dart';
import 'package:quax/group/feed_chunks_changed.dart';
import 'package:quax/group/refresh/background_refresh_pacer.dart';
import 'package:quax/group/refresh/background_refresh_scheduler.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/refresh/refresh_errors.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/subscriptions/refreshed_profiles.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/iterables.dart';

/// The loop sends nothing once the screen was not touched for this long.
const idleAfter = Duration(minutes: 2);

/// Refreshes the shown feed, one chunk at a time: when the user pulls it, when it opens late, and, for a feed of
/// several chunks, in a slow loop while the user reads it. Without an interval, only a pull or a retry searches. Tells
/// what failed.
class BackgroundRefreshModel extends Store<BackgroundRefreshState> {
  static final _log = Logger('BackgroundRefreshModel');

  final FeedCache cache;
  final RegulatedFetch fetch;
  final List<Account> Function() accounts;
  final Stream<void> accountsChanged;
  final Future<Map<String, List<FeedChunk>>> Function() feeds;
  final ShownFeedId shownFeed;

  /// How often the loop refreshes, null when nothing is sent without a gesture of the user.
  final Duration? Function() refreshInterval;
  final void Function(Iterable<UserWithExtra> authors) onAuthors;
  final Random random;

  /// The searches on their way, by chunk, telling whether X answered.
  final Map<String, Future<bool>> _searches = {};

  /// The chunks whose search the user waits for, which then hears of a rate limit too.
  final Set<String> _awaitedByUser = {};
  final Set<String> _retrying = {};
  final RefreshErrors _errors = RefreshErrors();
  Object? _guestError;

  final List<StreamSubscription<void>> _subscriptions = [];
  Disposer? _stopObservingShownFeed;
  Map<String, FeedChunk> _chunksByHash = {};
  List<RefreshChunk> _chunks = [];
  Map<String, RefreshTimes> _times = {};
  bool _loaded = false;
  int _reloads = 0;
  Future<void>? _reloading;
  bool _running = false;
  // The last touch of the screen: the loop sends nothing once the user left the app on screen alone
  DateTime? _lastActivity;
  // The loop waits its interval from this time, whatever the account
  DateTime? _loopWaitsFrom;
  Timer? _timer;
  // The login of each account, by account key, to tell a new login from a deletion
  Map<String, String> _logins = {};
  // Without account, one search is tried as a guest each time the app shows
  bool _guestSearchDue = false;

  BackgroundRefreshModel({
    required this.cache,
    required this.fetch,
    required this.accounts,
    required this.accountsChanged,
    required this.feeds,
    required this.shownFeed,
    required this.refreshInterval,
    required this.onAuthors,
    required this.random,
  }) : super(const BackgroundRefreshState());

  /// Follows the chunks of the feeds and the shown feed, and runs while [lifecycleState] says the app is on screen.
  Future<void> start(AppLifecycleState? lifecycleState) async {
    _logins = _loginsOf(accounts());
    _subscriptions
      ..add(FeedChunksChanged.changes.listen((_) => _reloadChunks()))
      ..add(accountsChanged.listen((_) => _onAccountsChanged()))
      ..add(fetch.successes.listen(_onSuccess));
    // The shown feed changes while the screens build, when they cannot be told anything
    _stopObservingShownFeed = shownFeed.observer(onState: (_) => scheduleMicrotask(_onFeedShown));
    lifecycleChanged(lifecycleState);
    await _reloadChunks();
  }

  @override
  Future<void> destroy() async {
    _running = false;
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _stopObservingShownFeed?.call();
    await super.destroy();
  }

  /// Runs while the app is visible, even without the focus.
  void lifecycleChanged(AppLifecycleState? state) {
    final running = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    if (running == _running) return;
    _running = running;
    if (running) {
      _guestSearchDue = true;
      _lastActivity = _now();
      _onFeedShown();
    } else {
      _timer?.cancel();
    }
  }

  /// Notes that the user touched the screen, which wakes the loop up when it slept.
  void userActive() {
    _lastActivity = _now();
    if (!(_timer?.isActive ?? false)) _scheduleLoop();
  }

  /// Follows the new [refreshInterval] at once.
  void refreshIntervalChanged() => _planAgain();

  /// Whether a search may leave without a gesture of the user.
  bool get _mayRefreshAlone => _running && refreshInterval() != null;

  /// Whether the loop would sleep before its next search, unless the user touches the screen meanwhile.
  bool get _nextSearchIsFar => (refreshInterval() ?? idleAfter) >= idleAfter;

  bool _isIdle(DateTime now) => _lastActivity == null || now.difference(_lastActivity!) >= idleAfter;

  Future<void> _reloadChunks() => _reloading = _readChunks();

  Future<void> _readChunks() async {
    final reload = ++_reloads;
    final Map<String, List<FeedChunk>> byFeed;
    final Map<String, RefreshTimes> times;
    try {
      byFeed = await feeds();
      times = await cache.refreshTimes();
    } catch (error, stackTrace) {
      return _log.severe('Could not read the chunks of the feeds', error, stackTrace);
    }
    // A reload started later already holds newer chunks
    if (reload != _reloads) return;
    _chunksByHash = chunksByHash(byFeed);
    _chunks = refreshChunksOf(byFeed);
    // The times known here may be newer than the ones written
    _times = {...times, ..._times}..removeWhere((hash, _) => !_chunksByHash.containsKey(hash));
    _errors.keepChunks(_chunksByHash.keys.toSet());
    if (_loaded) return _planAgain();
    _loaded = true;
    _loopWaitsFrom = _lastSearch();
    _onFeedShown();
  }

  /// The last search before the app was launched again: closing it does not reset the pace of the loop.
  DateTime? _lastSearch() {
    final now = _now();
    final past = _times.values.map((times) => times.attemptedAt).where((time) => !time.isAfter(now));
    return past.sorted((a, b) => b.compareTo(a)).firstOrNull;
  }

  /// Refreshes the feed that just showed when it is late. An edit of the feed waits for the loop instead.
  void _onFeedShown() {
    if (!_loaded) return;
    _refreshIfLate();
    _planAgain();
  }

  void _planAgain() {
    _searchAsGuestOnce();
    _scheduleLoop();
    _publish();
  }

  Iterable<RefreshChunk> get _shownChunks => _chunks.where((chunk) => chunk.feeds.contains(shownFeed.id));

  /// Refreshes one chunk of the shown feed, unless one was asked lately or X refuses every account. A feed of one chunk
  /// waits for the user to pull it, once it loaded.
  void _refreshIfLate() {
    final shown = _shownChunks.toList();
    if (!_mayRefreshAlone || accounts().isEmpty || !shown.any(_canLoad)) return;
    if (shown.length == 1 && _times[shown.single.hash]?.refreshedAt != null) return;
    if (shown.any((chunk) => _searches.containsKey(chunk.hash) || !isLate(_times[chunk.hash], _now()))) return;
    unawaited(_searchForUser(chunksByPriority(shown, _times, _now()).first.hash));
  }

  /// Refreshes the chunk of the feed made of [hashes] that needs it most, on a pull of the user. Returns once its posts
  /// are in the cache, telling whether X answered. A search of the feed already on its way is not sent twice.
  Future<bool> refreshFeed(Set<String> hashes) async {
    // The feed was just edited, or the app just started
    if (!hashes.every(_chunksByHash.containsKey)) await _latestReload();
    final chunks = _chunks.where((chunk) => hashes.contains(chunk.hash));
    final onItsWay = chunks.firstWhereOrNull((chunk) => _searches.containsKey(chunk.hash));
    final hash = (onItsWay ?? chunksByPriority(chunks, _times, _now()).firstOrNull)?.hash;
    return hash != null && await _awaitForUser(hash, () => _searches[hash] ?? _searchForUser(hash));
  }

  /// Waits for the chunks to be read, again if the feeds changed meanwhile.
  Future<void> _latestReload() async {
    for (Future<void>? awaited; awaited != _reloading;) {
      awaited = _reloading;
      await awaited;
    }
  }

  /// Sends the request of [failure] again, with its account. Another chunk of the shown feed stands in for one no feed
  /// is made of anymore.
  Future<void> retry(RefreshFailure failure) async {
    final account = accounts().firstWhereOrNull((saved) => accountKey(saved) == failure.account);
    final sameType = _shownChunks.where((chunk) => chunk.endpoint == failure.endpoint);
    final hash = _chunksByHash.containsKey(failure.hash)
        ? failure.hash
        : chunksByPriority(sameType, _times, _now()).firstOrNull?.hash;
    if (account == null || hash == null) {
      _errors.remove(failure);
      return _publish();
    }
    _retrying.add(failure.hash);
    _publish();
    await _awaitForUser(
      hash,
      () => _searches[hash] ?? _search(account, _chunksByHash[hash]!, RequestOrigin.gesture),
    );
    _retrying.remove(failure.hash);
    _publish();
  }

  Future<bool> _awaitForUser(String hash, Future<bool> Function() search) {
    _awaitedByUser.add(hash);
    return search().whenComplete(() => _awaitedByUser.remove(hash));
  }

  Future<bool> _searchForUser(String hash) {
    final chunk = _chunksByHash[hash]!;
    final account = _accountFor(endpointOf(chunk));
    return account == null ? _searchAsGuest(chunk) : _search(account, chunk, RequestOrigin.gesture);
  }

  /// The account to search with on a gesture: like any request of the user, one X refused only when no other is left.
  Account? _accountFor(String endpoint) {
    AccountEndpoint of(Account account) => AccountEndpoint(account: accountKey(account), endpoint: endpoint);
    final picked = AccountSelector(
      accounts(),
      hasCredit: (account) => fetch.status.hasCredit(of(account), _now()),
      isRefused: (account) => fetch.status.isRefused(of(account), loginId: account.id),
    ).pick(tried: const {});
    // Without credit left, the search tells when to try again
    return picked ?? accounts().firstOrNull;
  }

  void _searchAsGuestOnce() {
    final chunk = _chunksByHash[_shownChunks.firstOrNull?.hash];
    if (!_mayRefreshAlone || !_guestSearchDue || accounts().isNotEmpty || chunk == null) return;
    _guestSearchDue = false;
    if (!_searches.containsKey(chunk.hash)) unawaited(_searchAsGuest(chunk));
  }

  /// Searches [chunk] as a guest, and tells when it fails that an account is needed.
  Future<bool> _searchAsGuest(FeedChunk chunk) => _track(chunk, () async {
    try {
      await _noteAnswer(chunk, await _firstPageOf(chunk, fetch.get));
      _guestError = null;
      return true;
    } catch (_) {
      // An account added meanwhile makes the guest search pointless
      if (accounts().isEmpty) _guestError = NoAccountAvailableException();
      return false;
    }
  });

  /// Searches [chunk] with [account], and tells whether X answered.
  Future<bool> _search(Account account, FeedChunk chunk, RequestOrigin origin) => _track(chunk, () async {
    var sent = fetch.lastSent;
    var reachedX = false;
    if (origin == RequestOrigin.gesture) _loopWaitsFrom = _now();
    try {
      final page = await _firstPageOf(chunk, (uri) async {
        final response = await fetch.sendAs(account, uri, origin, onSent: (number) => sent = number);
        reachedX = true;
        return response;
      });
      await _noteAnswer(chunk, page);
      return true;
    } on AccountGoneException {
      return false;
    } catch (error) {
      final accountEndpoint = AccountEndpoint(account: accountKey(account), endpoint: endpointOf(chunk));
      // X may have got a request that timed out
      final attempted =
          reachedX ||
          error is TimeoutException ||
          error is AccountSuspendedException ||
          error is SessionRejectedException;
      if (attempted) _noteAttempt(chunk, error);
      _noteError(chunk, accountEndpoint, error, loginId: account.id, sent: sent);
      return false;
    }
  });

  /// Runs [search], the only one of [chunk] until it ends.
  Future<bool> _track(FeedChunk chunk, Future<bool> Function() search) {
    final running = search();
    _searches[chunk.hash] = running;
    _publish();
    // The search took its turn before its first await: the loop now waits after it
    _scheduleLoop();
    return running.whenComplete(() {
      _searches.remove(chunk.hash);
      _publish();
      _scheduleLoop();
    });
  }

  Future<TweetStatus> _firstPageOf(FeedChunk chunk, Future<http.Response> Function(Uri uri) send) async {
    final page = await fetchChunkPage(chunk, null, send: (uri) => send(uri).then(checkStatusCode));
    if (page.chains.isEmpty && page.error != null) throw page.error!;
    return page;
  }

  /// Notes the answer of X to [chunk] in memory at once, then in the cache.
  Future<void> _noteAnswer(FeedChunk chunk, TweetStatus page) async {
    final now = _now();
    _times[chunk.hash] = (refreshedAt: now, attemptedAt: now);
    _errors.chunkAnswered(chunk.hash);
    onAuthors(authorsOf(page.chains));
    await cache.storeFirstPage(chunk.hash, page);
    await cache.recordRefreshed(chunk.hash, now, hasUnrelatedPosts: containsUnrelatedTweets(chunk, page));
  }

  /// Notes that X did not answer [chunk], which then goes behind the others, unless it only asked to wait.
  void _noteAttempt(FeedChunk chunk, Object error) {
    if (_isRateLimit(error)) return;
    final now = _now();
    _times[chunk.hash] = (refreshedAt: _times[chunk.hash]?.refreshedAt, attemptedAt: now);
    unawaited(cache.recordFailedAttempt(chunk.hash, now));
  }

  void _noteError(
    FeedChunk chunk,
    AccountEndpoint accountEndpoint,
    Object error, {
    required String loginId,
    required int sent,
  }) {
    // The loop just waits for the end of the window
    if (_isRateLimit(error) && !_awaitedByUser.contains(chunk.hash)) return;
    // The error of a login the user replaced since would bring back a card just dropped
    if (_logins[accountEndpoint.account] != loginId) return;
    _errors.add((
      error: error,
      hash: chunk.hash,
      account: accountEndpoint.account,
      endpoint: accountEndpoint.endpoint,
      sent: sent,
    ));
  }

  /// Takes an added account into the rotation, and forgets what was known of an account deleted or logged in again.
  void _onAccountsChanged() {
    final logins = _loginsOf(accounts());
    for (final key in _logins.keys.where((key) => logins[key] != _logins[key])) {
      if (logins.containsKey(key)) {
        _errors.accountLoggedInAgain(key);
      } else {
        fetch.status.forget(key);
        _errors.accountDeleted(key);
      }
    }
    _logins = logins;
    if (logins.isNotEmpty) _guestError = null;
    _onFeedShown();
  }

  void _onSuccess(RequestSucceeded success) {
    _errors.accountSucceeded(success.accountEndpoint, success.sent);
    _publish();
  }

  /// Plans the next request of the loop, unless the user would be idle by then: the next touch plans it again.
  void _scheduleLoop() {
    _timer?.cancel();
    final interval = refreshInterval();
    if (!_mayRefreshAlone || !_loaded || interval == null) return;
    final plan = planNextRefresh(_refreshState(interval), random);
    if (plan == null || _isIdle(plan.start)) return;
    final wait = plan.start.difference(_now());
    _timer = Timer(wait.isNegative ? Duration.zero : wait, () => _sendPlanned(plan));
  }

  RefreshState _refreshState(Duration interval) => RefreshState(
    chunks: _chunks,
    times: _times,
    chunksInFlight: _searches.keys.toSet(),
    shownFeed: shownFeed.id,
    accounts: accounts(),
    endpointStatus: fetch.status,
    regulator: fetch.regulator,
    waitsFrom: _loopWaitsFrom,
    interval: interval,
    now: _now(),
  );

  /// Sends the planned request, unless its account can no longer send or a request of the user took its turn.
  void _sendPlanned(PlannedRefresh plan) {
    final now = _now();
    final account = accounts().firstWhereOrNull((saved) => saved.id == plan.account.id);
    final accountEndpoint = AccountEndpoint(account: accountKey(plan.account), endpoint: plan.chunk.endpoint);
    final canSend =
        !_isIdle(now) &&
        account != null &&
        !fetch.status.isRefused(accountEndpoint, loginId: account.id) &&
        backgroundMayUseCredit(fetch.status.limitOf(accountEndpoint, now)) &&
        !fetch.regulator.earliestStart(accountEndpoint, RequestOrigin.background, now).isAfter(now);
    if (!canSend) return _scheduleLoop();
    unawaited(_search(account, _chunksByHash[plan.chunk.hash]!, RequestOrigin.background));
  }

  void _publish() {
    final neverLoaded = _chunks.where((chunk) => _times[chunk.hash]?.refreshedAt == null);
    final inFlight = neverLoaded.where((chunk) => _searches.containsKey(chunk.hash));
    final waiting = neverLoaded.where((chunk) => !_searches.containsKey(chunk.hash));
    final toLoad = [...inFlight, if (!_nextSearchIsFar) ...waiting.where(_canLoad)];
    final awaitingPull = [if (_nextSearchIsFar) ...waiting];
    update(
      BackgroundRefreshState(
        accountErrors: _errors.byAccount,
        chunkErrors: _errors.byChunk,
        retrying: Set.of(_retrying),
        guestError: _guestError,
        toLoad: _loaded ? toLoad.map((chunk) => chunk.hash).toSet() : null,
        awaitingPull: _loaded ? awaitingPull.map((chunk) => chunk.hash).toSet() : const {},
      ),
    );
  }

  /// Whether an account can still load [chunk]: one X did not refuse on its endpoint.
  bool _canLoad(RefreshChunk chunk) => accounts().any(
    (account) => !fetch.status.isRefused(
      AccountEndpoint(account: accountKey(account), endpoint: chunk.endpoint),
      loginId: account.id,
    ),
  );

  DateTime _now() => fetch.now();
}

bool _isRateLimit(Object error) =>
    error is RateLimitedException || (error is HttpException && error.statusCode == 429);

Map<String, String> _loginsOf(List<Account> accounts) => {
  for (final account in accounts) accountKey(account): account.id,
};

/// Each chunk of [byFeed] by its hash, once.
Map<String, FeedChunk> chunksByHash(Map<String, List<FeedChunk>> byFeed) => {
  for (final chunk in byFeed.values.expand((chunks) => chunks)) chunk.hash: chunk,
};

/// The chunks of [byFeed] to refresh, each once with all the feeds made of it.
List<RefreshChunk> refreshChunksOf(Map<String, List<FeedChunk>> byFeed) {
  // The hash of a chunk is computed at each read
  final hashesByFeed = byFeed.map((feed, chunks) => MapEntry(feed, chunks.map((chunk) => chunk.hash).toSet()));
  return chunksByHash(byFeed).entries.map((entry) {
    final feeds = hashesByFeed.entries.where((feed) => feed.value.contains(entry.key)).map((feed) => feed.key);
    return RefreshChunk(entry.key, endpointOf(entry.value), feeds.toSet());
  }).toList();
}
