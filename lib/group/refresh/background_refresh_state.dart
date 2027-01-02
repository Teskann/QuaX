import 'package:quax/group/refresh/refresh_errors.dart';

/// What the background refresh tells the screens: its errors, and the chunks still to load.
class BackgroundRefreshState {
  /// The errors that come from an account (no network, a timeout, a refusal or an HTTP error of X), by account key.
  final Map<String, RefreshFailure> accountErrors;

  /// Errors that come from a chunk, such as a list or a community deleted, by hash.
  final Map<String, RefreshFailure> chunkErrors;

  /// The error of the search tried as a guest when there is no account.
  final Object? guestError;

  /// The chunks X never answered that are loading, or soon will by themselves. Null until the refresh read the chunks
  /// of the feeds.
  final Set<String>? toLoad;

  /// The chunks X never answered that wait for the user to pull the feed.
  final Set<String> awaitingPull;

  /// The chunks whose failed request the user sends again.
  final Set<String> retrying;

  const BackgroundRefreshState({
    this.accountErrors = const {},
    this.chunkErrors = const {},
    this.guestError,
    this.toLoad,
    this.awaitingPull = const {},
    this.retrying = const {},
  });
}
