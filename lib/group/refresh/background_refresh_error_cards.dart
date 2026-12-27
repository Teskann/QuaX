import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/refresh/refresh_errors.dart';
import 'package:quax/ui/errors.dart';

/// The errors of the background refresh for a feed made of [chunks]: one card per account, or one for all of them
/// when they all failed the same way, then one card per chunk that failed. Without account, the card that asks for one.
class BackgroundRefreshErrorCards extends StatelessWidget {
  final List<FeedChunk> chunks;

  const BackgroundRefreshErrorCards({super.key, required this.chunks});

  @override
  Widget build(BuildContext context) {
    final refresh = context.read<BackgroundRefreshModel?>();
    if (refresh == null) return const SizedBox.shrink();
    return ScopedBuilder<BackgroundRefreshModel, BackgroundRefreshState>(
      // The builder keeps its cards until the store changes, even for other chunks
      key: ValueKey(chunks.map((chunk) => chunk.hash).join()),
      store: refresh,
      onState: (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.guestError case final error?)
            ErrorCard(error: error, stackTrace: null, prefix: (l10n) => l10n.unable_to_load_the_tweets_for_the_feed),
          ..._accountCards(state, refresh),
          ..._chunkCards(state, refresh),
        ],
      ),
    );
  }

  List<Widget> _accountCards(BackgroundRefreshState state, BackgroundRefreshModel refresh) {
    final failures = state.accountErrors.values.toList();
    if (failures.isEmpty) return const [];
    // F56: one card for several accounts that failed the same way
    if (failures.length > 1 && failures.every((failure) => _sameError(failure.error, failures.first.error))) {
      return [_card(failures.first, state, refresh)];
    }
    // With one account, there is no doubt about which one failed
    final nameAccounts = refresh.accounts().length > 1;
    String? nameOf(RefreshFailure failure) =>
        nameAccounts && !_namesItsAccount(failure.error) ? '@${failure.account}' : null;
    return [for (final failure in failures) _card(failure, state, refresh, about: nameOf(failure))];
  }

  List<Widget> _chunkCards(BackgroundRefreshState state, BackgroundRefreshModel refresh) => [
    for (final chunk in chunks)
      if (state.chunkErrors[chunk.hash] case final failure?) _card(failure, state, refresh, about: chunkLabel(chunk)),
  ];

  Widget _card(RefreshFailure failure, BackgroundRefreshState state, BackgroundRefreshModel refresh, {String? about}) =>
      ErrorCard(
        error: failure.error,
        stackTrace: null,
        prefix: (l10n) => l10n.unable_to_load_the_tweets_for_the_feed,
        about: about,
        // F58: the button is not offered while its request is on its way
        onRetry: state.retrying.contains(failure.hash) ? null : () => refresh.retry(failure),
      );
}

/// Whether the card of [error] already says which account it is about.
bool _namesItsAccount(Object error) => error is AccountSuspendedException || error is SessionRejectedException;

/// Whether two errors are the same for the user: of the same kind, and of the same HTTP code.
bool _sameError(Object a, Object b) =>
    a.runtimeType == b.runtimeType &&
    // Each of these accounts has its own appeal or login
    !_namesItsAccount(a) &&
    (a is! HttpException || (b is HttpException && a.statusCode == b.statusCode));

/// The subscriptions a chunk loads, as the user knows them.
String chunkLabel(FeedChunk chunk) => switch (chunk) {
  CommunityFeedChunk(:final community) => community.name,
  ListFeedChunk(:final list) => list.name,
  SharedSearchFeedChunk(:final subscriptions) => subscriptions.map((subscription) => subscription.name).join(', '),
};
