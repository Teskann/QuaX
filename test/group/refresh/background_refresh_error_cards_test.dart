import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/refresh/background_refresh_error_cards.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';
import 'package:quax/group/refresh/background_refresh_state.dart';
import 'package:quax/group/refresh/refresh_errors.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/ui/errors.dart';

import '../../helpers/recording_feed_cache.dart';
import '../../helpers/regulated_fetch.dart';
import '../../subscriptions/fixtures.dart';
import '../../ui/pump_app.dart';

final _list = ListFeedChunk(followedList('Dart news'), includeReplies: true, includeRetweets: true);

RefreshFailure _failure(Object error, {String account = 'alice', String? hash}) =>
    (error: error, hash: hash ?? _list.hash, account: account, endpoint: searchTimelinePath, sent: 1);

RefreshFailure _suspensionOf(String account) => _failure(
  AccountSuspendedException(
    Account(id: 'csrf-$account', authHeader: '{}', screenName: account),
    HttpException(xResponse(403, body: '{"errors":[{"code":64}]}'))),
  account: account,
);

Future<void> _pump(
  WidgetTester tester,
  BackgroundRefreshState state, {
  List<String> accounts = const ['alice', 'bob'],
}) {
  final refresh = BackgroundRefreshModel(
    cache: RecordingFeedCache(),
    fetch: ScriptedX().fetch,
    accounts: () => accounts.map(testAccount).toList(),
    accountsChanged: const Stream.empty(),
    feeds: () async => const {},
    shownFeed: ShownFeedId(),
    refreshInterval: () => null,
    onAuthors: (_) {},
    random: Random(1),
  )..update(state);
  return pumpInApp(
    tester,
    Provider<BackgroundRefreshModel?>.value(
      value: refresh,
      child: BackgroundRefreshErrorCards(chunks: [_list]),
    ),
  );
}

void main() {
  group('F55, F56: the cards of the errors of the refresh', () {
    testWidgets('Should name each account in its card when they failed differently', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {
            'alice': _failure(const SocketException('No network')),
            'bob': _failure(TimeoutException('X took too long'), account: 'bob'),
          },
        ),
      );

      expect(find.byType(ErrorCard), findsNWidgets(2), reason: 'F56: the accounts failed differently, one card each');
      expect(
        find.descendant(of: find.byType(ErrorCard), matching: find.text('@alice')),
        findsOneWidget,
        reason: 'The card itself names the account, with no text around it',
      );
    });

    testWidgets('Should show one card without name when every account failed the same way', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {
            'alice': _failure(const SocketException('No network')),
            'bob': _failure(const SocketException('No network'), account: 'bob'),
          },
        ),
      );

      expect(find.byType(ErrorCard), findsOneWidget, reason: 'F56: one card is enough for the same error');
      expect(find.textContaining('alice'), findsNothing, reason: 'It names no account');
    });

    testWidgets('Should show a card per account when their HTTP errors differ', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {
            'alice': _failure(HttpException(xResponse(503))),
            'bob': _failure(HttpException(xResponse(500)), account: 'bob'),
          },
        ),
      );

      expect(find.byType(ErrorCard), findsNWidgets(2), reason: 'F56: a 503 and a 500 are not the same error');
      expect(find.textContaining('@bob'), findsOneWidget, reason: 'Each card names its account');
    });

    testWidgets('Should name the subscription of a chunk that failed', (tester) async {
      await _pump(tester, BackgroundRefreshState(chunkErrors: {_list.hash: _failure(NotFoundException())}));

      expect(find.text('Dart news'), findsOneWidget, reason: 'The card says which subscription failed');
    });

    testWidgets('F58 Should not offer Retry while its request is on its way', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {'alice': _failure(const SocketException('No network'))},
          retrying: {_list.hash},
        ),
      );

      expect(find.text('Retry'), findsNothing, reason: 'The request is being sent again');
    });

    testWidgets('Should name the account in error among several', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(accountErrors: {'alice': _failure(const SocketException('No network'))}),
      );

      expect(find.text('@alice'), findsOneWidget, reason: 'The user cannot guess which account failed');
    });

    testWidgets('Should show nothing but the error when there is a single account', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(accountErrors: {'alice': _failure(const SocketException('No network'))}),
        accounts: ['alice'],
      );

      expect(find.textContaining('alice'), findsNothing, reason: 'There is no doubt about which account failed');
    });

    testWidgets('Should name a suspended account in the title, even when it is the only one', (tester) async {
      await _pump(tester, BackgroundRefreshState(accountErrors: {'alice': _suspensionOf('alice')}), accounts: ['alice']);

      expect(find.text('𝕏 suspended your account (@alice)'), findsOneWidget, reason: 'The title says it all');
      expect(find.text('@alice'), findsNothing, reason: 'The name is not repeated below');
    });

    testWidgets('Should show a card for each suspended account', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(accountErrors: {'alice': _suspensionOf('alice'), 'bob': _suspensionOf('bob')}),
        accounts: ['alice', 'bob'],
      );

      for (final name in ['alice', 'bob']) {
        expect(find.text('𝕏 suspended your account (@$name)'), findsOneWidget, reason: 'Each one is appealed apart');
      }
    });

    testWidgets('Should offer to log in again on each account whose session expired', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(
          accountErrors: {
            for (final name in ['alice', 'bob']) name: _failure(SessionRejectedException(name), account: name),
          },
        ),
      );

      expect(find.text(L10n.current.log_in_again), findsNWidgets(2), reason: 'Each account needs its own login');
      expect(find.text('@alice'), findsNothing, reason: 'The title already names the account');
    });

    testWidgets('F58 Should offer Retry, which sends the request again', (tester) async {
      await _pump(
        tester,
        BackgroundRefreshState(accountErrors: {'alice': _failure(const SocketException('No network'))}),
      );

      expect(find.text('Retry'), findsOneWidget, reason: 'The request can be sent again');
    });
  });
}
