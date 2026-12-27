import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/regulated_fetch.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/feed_chunk.dart';
import 'package:quax/group/feed_chunk_page.dart';

import '../helpers/regulated_fetch.dart';

void main() {
  final alice = testAccount('alice');
  final bob = testAccount('bob');
  final searchUri = Uri.https('x.com', '/i/api/graphql/q/SearchTimeline');
  final aliceSearch = AccountEndpoint(account: 'alice', endpoint: searchUri.path);
  ScriptedX? x;

  ScriptedX install(ScriptedX scripted) => (x = scripted)..install();

  tearDown(() {
    x?.uninstall();
    x = null;
  });

  List<Object> outcome(Future<Object?> request) {
    final ended = <Object>[];
    request.then((value) => ended.add(value ?? 'done'), onError: (Object error) => ended.add(error));
    return ended;
  }

  Future<http.Response> fetch() => x!.fetch.get(searchUri);

  Duration gapBetween(SentRequest first, SentRequest second) => second.at.difference(first.at);

  Matcher resetsAt(DateTime resetAt) => isA<RateLimitedException>().having(
    (e) => e.availableAt?.difference(resetAt).inSeconds.abs(),
    'seconds from the end of the window',
    lessThanOrEqualTo(1),
  );

  group('F2: every request of the app goes through the regulator', () {
    test('Should send the searches of Twitter through RegulatedFetch', () async {
      install(ScriptedX());

      await Twitter.searchTweets('from:quax');

      expect(x!.sent.map((request) => request.operation), [
        'SearchTimeline',
      ], reason: 'A search of the app should reach X through the regulator, or it would escape its pace');
    });

    test('Should send the posts of a community through RegulatedFetch', () async {
      install(ScriptedX());

      await Twitter.getCommunityTweets('1');

      expect(x!.sent.map((request) => request.operation), [
        'CommunityTweetsTimeline',
      ], reason: 'The posts of a community should reach X through the regulator');
    });

    test('Should send the page of a chunk with the given send function', () async {
      install(ScriptedX());
      final sentBy = <Uri>[];

      await fetchChunkPage(
        SharedSearchFeedChunk(const [], includeReplies: true, includeRetweets: true),
        null,
        send: (uri) async {
          sentBy.add(uri);
          return xResponse(200);
        },
      );

      expect(sentBy, hasLength(1), reason: 'The background refresh sends its requests itself, with its own account');
      expect(x!.sent, isEmpty, reason: 'The client should not send the page a second time');
    });

    test('Should give the endpoint each chunk is asked for on', () async {
      final chunks = [
        SharedSearchFeedChunk(const [], includeReplies: true, includeRetweets: true),
        CommunityFeedChunk(CommunitySubscription(id: '1', name: 'Dart', bannerUrl: null, createdAt: DateTime(2026))),
      ];
      final sentTo = <String>[];
      for (final chunk in chunks) {
        await fetchChunkPage(
          chunk,
          null,
          send: (uri) async {
            sentTo.add(uri.path);
            return xResponse(200);
          },
        );
      }

      expect(sentTo, chunks.map(endpointOf), reason: 'The refresh counts the quota of the endpoint X gets');
    });

    test('Should send a guest request when there is no account', () async {
      install(ScriptedX(accounts: []));

      await fetch();

      expect(x!.sent.single.account, isNull, reason: 'Without an account, a guest request should still be tried');
    });

    test('Should throw NoAccountAvailableException when the guest request fails', () async {
      install(ScriptedX(accounts: [], answer: (_, _) => xResponse(403)));

      await expectLater(
        fetch(),
        throwsA(isA<NoAccountAvailableException>()),
        reason: 'The user should be invited to add an account',
      );
    });

    test('Should send a guest request when every account is deleted during the wait', () {
      fakeAsync((async) {
        install(ScriptedX(accounts: [alice], random: Random(1)));
        fetch();
        async.elapse(Duration.zero);
        final second = outcome(fetch());
        async.elapse(Duration.zero);
        x!.accounts = [];
        async.elapse(const Duration(seconds: 11));

        expect(second.single, isA<http.Response>(), reason: 'The app has no account left, so it should ask as a guest');
        expect(x!.sent.last.account, isNull, reason: 'A deleted account should never send a request');
      });
    });
  });

  group('F3: two requests of the same type of an account are always spaced', () {
    test('Should space two searches asked at the same moment', () {
      fakeAsync((async) {
        install(ScriptedX(random: Random(2)));
        fetch();
        fetch();
        async.elapse(const Duration(seconds: 11));

        expect(x!.sent, hasLength(2), reason: 'Both searches should be sent');
        expect(
          gapBetween(x!.sent[0], x!.sent[1]),
          greaterThanOrEqualTo(const Duration(seconds: 2)),
          reason: 'Two searches of the same account should never leave together',
        );
      });
    });

    test('Should space two guest searches', () {
      fakeAsync((async) {
        install(ScriptedX(accounts: [], random: Random(3)));
        fetch();
        fetch();
        async.elapse(const Duration(seconds: 11));

        expect(
          gapBetween(x!.sent[0], x!.sent[1]),
          greaterThanOrEqualTo(const Duration(seconds: 2)),
          reason: 'Guest requests are paced too, under the key of the guest',
        );
      });
    });

    test('Should keep the gap when the clock of the phone is set back', () {
      fakeAsync((async) {
        final launch = DateTime(2026, 12, 21, 12);
        final sentAfter = <Duration>[];
        install(
          ScriptedX(
            random: Random(4),
            now: () => launch.add(async.elapsed),
            answer: (_, _) {
              sentAfter.add(async.elapsed);
              return xResponse(200);
            },
          ),
        );
        fetch();
        async.elapse(Duration.zero);
        withClock(Clock.fixed(launch.subtract(const Duration(hours: 1))), fetch);
        async.elapse(const Duration(seconds: 11));

        expect(sentAfter, hasLength(2), reason: 'A clock set back should not hold the search for an hour');
        expect(
          sentAfter[1] - sentAfter[0],
          allOf(greaterThanOrEqualTo(const Duration(seconds: 2)), lessThanOrEqualTo(const Duration(seconds: 10))),
          reason: 'The wait goes by the time of the app, whatever the clock of the phone says',
        );
      });
    });

    test('Should count the time the phone slept, and never go back', () {
      final launch = DateTime(2026, 12, 21, 22);
      var phone = launch;
      withClock(Clock(() => phone), () {
        // A stopwatch stands still while the phone sleeps
        final time = AppClock(stopwatch: Clock.fixed(launch).stopwatch());

        phone = launch.add(const Duration(hours: 9));
        expect(time.now(), phone, reason: 'The night passed for the app too');

        phone = launch;
        expect(time.now(), launch.add(const Duration(hours: 9)), reason: 'A phone set back does not take the app back');
      });
    });

    test('Should count the timeout of 30 s from the moment the request leaves', () {
      fakeAsync((async) {
        install(ScriptedX(random: Random(5)));
        fetch();
        async.elapse(Duration.zero);
        x!.answer = (_, _) => Future.delayed(const Duration(seconds: 29), () => xResponse(200));
        final second = outcome(fetch());
        async.elapse(const Duration(seconds: 40));

        expect(
          second.single,
          isA<http.Response>(),
          reason: 'X answered 29 s after the request left: the wait for its turn should not count in its timeout',
        );
      });
    });

    test('Should record the quota of an answer that comes after the timeout', () {
      fakeAsync((async) {
        install(
          ScriptedX(
            answer: (_, _) => Future.delayed(
              const Duration(seconds: 40),
              () => xResponse(200, remaining: 42, resetIn: const Duration(minutes: 15)),
            ),
          ),
        );
        final request = outcome(fetch());
        async.elapse(const Duration(seconds: 41));

        expect(request.single, isA<TimeoutException>(), reason: 'The user gets the timeout after 30 s');
        expect(
          x!.fetch.status.limitOf(aliceSearch, clock.now())?.remaining,
          42,
          reason: 'X counted the request even though the app stopped waiting for it',
        );
      });
    });

    test('Should pick another account when the account is deleted during the wait', () {
      fakeAsync((async) {
        install(ScriptedX(accounts: [alice], random: Random(6)));
        fetch();
        async.elapse(Duration.zero);
        final second = outcome(fetch());
        async.elapse(Duration.zero);
        x!.accounts = [bob];
        async.elapse(const Duration(seconds: 11));

        expect(second.single, isA<http.Response>(), reason: 'Another account was there to send the search');
        expect(x!.sent.map((request) => request.account), [
          'alice',
          'bob',
        ], reason: 'A deleted account should never send a request');
      });
    });

    test('Should send with the new session of an account that logs in again during the wait', () {
      fakeAsync((async) {
        final sessions = <String?>[];
        install(
          ScriptedX(
            accounts: [alice],
            random: Random(7),
            answer: (_, account) {
              sessions.add(account?.id);
              return xResponse(200);
            },
          ),
        );
        fetch();
        async.elapse(Duration.zero);
        fetch();
        async.elapse(Duration.zero);
        x!.accounts = [Account(id: 'new-csrf', authHeader: '{}', screenName: 'alice')];
        async.elapse(const Duration(seconds: 11));

        expect(sessions, [
          alice.id,
          'new-csrf',
        ], reason: 'The account kept its turn, and X would refuse its old session');
      });
    });
  });

  group('Rate limits', () {
    test('Should try another account after a 429', () async {
      var answered = 0;
      install(ScriptedX(accounts: [alice, bob], answer: (_, _) => xResponse(answered++ == 0 ? 429 : 200)));

      final response = await fetch();

      expect(response.statusCode, 200, reason: 'The other account still had a credit for the search');
      expect(
        x!.sent.map((request) => request.account).toSet(),
        hasLength(2),
        reason: 'The search should be sent again with the other account, not the rate limited one',
      );
    });

    test('Should throw RateLimitedException without sending once every quota is spent', () async {
      install(ScriptedX(answer: (_, _) => xResponse(200, remaining: 0, resetIn: const Duration(minutes: 15))));
      await fetch();

      await expectLater(
        fetch(),
        throwsA(resetsAt(clock.now().add(const Duration(minutes: 15)))),
        reason: 'X said the quota is spent, so the user should be told when it comes back',
      );
      expect(x!.sent, hasLength(1), reason: 'A request with no credit left would only get a 429');
    });

    test('Should throw RateLimitedException when every account got a 429', () async {
      install(
        ScriptedX(
          accounts: [alice, bob],
          answer: (_, _) => xResponse(429, remaining: 0, resetIn: const Duration(minutes: 7)),
        ),
      );

      await expectLater(
        fetch(),
        throwsA(resetsAt(clock.now().add(const Duration(minutes: 7)))),
        reason: 'The user should be told when the first account gets its quota back',
      );
      expect(x!.sent, hasLength(2), reason: 'Each account should be tried once');
    });
  });

  group('F60: a 401 sets the account aside', () {
    test('Should throw SessionRejectedException at once', () async {
      install(ScriptedX(accounts: [alice, bob], answer: (_, _) => xResponse(401)));

      await expectLater(
        fetch(),
        throwsA(isA<SessionRejectedException>()),
        reason: 'The user should be offered to log in again',
      );
      expect(x!.sent, hasLength(1), reason: 'Only rate limits make the request try another account');
    });

    test('Should record the 401 for the account', () async {
      install(ScriptedX(answer: (_, _) => xResponse(401)));

      await expectLater(fetch(), throwsA(isA<SessionRejectedException>()), reason: 'X refused the session');
      expect(x!.fetch.status.isRefused(aliceSearch, loginId: alice.id), isTrue, reason: 'X no longer accepts the session of the account');
    });

    test('Should not ask to log in again to an account deleted while it was sent', () {
      fakeAsync((async) {
        install(
          ScriptedX(
            answer: (_, account) =>
                account == null ? xResponse(200) : Future.delayed(const Duration(seconds: 5), () => xResponse(401)),
          ),
        );
        final request = outcome(fetch());
        async.elapse(const Duration(seconds: 1));
        x!.accounts = [];
        async.elapse(const Duration(seconds: 5));

        expect(
          request.single,
          isA<http.Response>(),
          reason: 'The user deleted the account, so its session does not matter anymore',
        );
      });
    });

    test('Should not record the answer of an account deleted while it was sent', () {
      fakeAsync((async) {
        install(ScriptedX(answer: (_, _) => Future.delayed(const Duration(seconds: 5), () => xResponse(403))));
        final request = outcome(fetch());
        async.elapse(const Duration(seconds: 1));
        x!.accounts = [];
        async.elapse(const Duration(seconds: 5));

        expect(x!.sent, hasLength(1), reason: 'The request left before the account was deleted');
        expect(request.single, isA<http.Response>(), reason: 'The answer of X still goes back to the caller');
        expect(
          x!.fetch.status.isRefused(aliceSearch, loginId: alice.id),
          isFalse,
          reason: 'The account was deleted, so nothing should be kept of it once it logs in again',
        );
      });
    });
  });

  group('F65: other errors change nothing to the rotation of the accounts', () {
    test('Should surface a 404 and keep the account', () async {
      install(ScriptedX(answer: (_, _) => xResponse(404)));

      final response = await fetch();

      expect(response.statusCode, 404, reason: 'The client turns it into NotFoundException');
      expect(x!.fetch.status.isRefused(aliceSearch, loginId: alice.id), isFalse, reason: 'A 404 says nothing against the account');
    });
  });

  group('F63: requests of the user take an account X refused only when there is no other', () {
    test('Should send with another account after a 403', () async {
      install(ScriptedX(accounts: [alice], answer: (_, account) => xResponse(account == alice ? 403 : 200)));
      await fetch();
      x!.accounts = [alice, bob];

      for (var i = 0; i < 10; i++) {
        await fetch();
      }

      expect(x!.sent.skip(1).map((request) => request.account).toSet(), {'bob'},
          reason: 'X just forbade the search to alice');
    });

    test('Should still send with an account X refused when it is the only one', () async {
      install(ScriptedX(accounts: [alice], answer: (_, _) => xResponse(403)));
      await fetch();

      await fetch();

      expect(x!.sent.map((request) => request.account), ['alice', 'alice'], reason: 'There is no other account to try');
    });

    test('Should switch to another account when X refuses the account during its wait', () {
      fakeAsync((async) {
        install(
          ScriptedX(
            accounts: [alice],
            random: Random(8),
            answer: (_, account) => account == alice
                ? Future.delayed(const Duration(seconds: 1), () => xResponse(403))
                : xResponse(200),
          ),
        );
        fetch();
        async.elapse(Duration.zero);
        fetch();
        async.elapse(Duration.zero);
        x!.accounts = [alice, bob];
        async.elapse(const Duration(seconds: 11));

        expect(
          x!.sent.map((request) => request.account),
          ['alice', 'bob'],
          reason: 'Alice got a 403 while the second search waited, and bob was fine',
        );
      });
    });

    test('Should come back to the refused account when the other one is rate limited', () {
      fakeAsync((async) {
        install(
          ScriptedX(
            accounts: [alice],
            random: Random(9),
            answer: (_, account) => account == alice
                ? Future.delayed(const Duration(seconds: 1), () => xResponse(403))
                : xResponse(429),
          ),
        );
        fetch();
        async.elapse(Duration.zero);
        final second = outcome(fetch());
        async.elapse(Duration.zero);
        x!.accounts = [alice, bob];
        async.elapse(const Duration(seconds: 30));

        expect(
          x!.sent.map((request) => request.account),
          ['alice', 'bob', 'alice'],
          reason: 'Bob got a 429, so alice, though refused, is the only account left to try',
        );
        expect(second.single, isA<http.Response>(), reason: 'The search should not end in a rate limit error');
      });
    });

    test('Should send with another account after a 401', () async {
      install(ScriptedX(accounts: [alice], answer: (_, account) => xResponse(account == alice ? 401 : 200)));
      await expectLater(fetch(), throwsA(isA<SessionRejectedException>()), reason: 'X refused the session');
      x!.accounts = [alice, bob];

      for (var i = 0; i < 10; i++) {
        await fetch();
      }

      expect(x!.sent.skip(1).map((request) => request.account).toSet(), {'bob'},
          reason: 'A 401 refuses alice on every endpoint');
    });

    test('Should send once when X refused every account', () async {
      install(ScriptedX(accounts: [alice], answer: (_, _) => xResponse(403)));
      await fetch();
      x!.accounts = [bob];
      await fetch();
      x!.accounts = [alice, bob];

      final response = await fetch();

      expect(response.statusCode, 403, reason: 'With no fine account left, the refused one still sends');
      expect(x!.sent, hasLength(3), reason: 'The request should be sent once, not passed from one account to the other');
    });

    test('Should forget a refusal once the account logs in again', () async {
      install(ScriptedX(accounts: [alice], answer: (_, _) => xResponse(401)));
      await expectLater(fetch(), throwsA(isA<SessionRejectedException>()), reason: 'X refused the session');
      final loggedInAgain = Account(id: 'new-csrf', authHeader: '{}', screenName: 'alice');

      expect(x!.fetch.status.isRefused(aliceSearch, loginId: loggedInAgain.id), isFalse,
          reason: 'X refused the old session, not the new one');
    });
  });
  group('The requests of the background refresh', () {
    Future<http.Response> sendInBackground(Account account) => x!.fetch.sendAs(account, searchUri, RequestOrigin.background);

    test('Should send with the account the refresh picked', () async {
      final ids = <String?>[];
      install(
        ScriptedX(
          accounts: [alice, bob],
          answer: (_, account) {
            ids.add(account?.id);
            return xResponse(200);
          },
        ),
      );

      final response = await sendInBackground(bob);

      expect(response.statusCode, 200, reason: 'X answered the request');
      expect(ids, [bob.id], reason: 'The refresh picked bob, with his session, not a random account');
    });

    test('Should throw AccountGoneException when the account is deleted before X answers', () {
      fakeAsync((async) {
        install(ScriptedX(answer: (_, _) => Future.delayed(const Duration(seconds: 5), () => xResponse(200))));
        final request = outcome(sendInBackground(alice));
        async.elapse(const Duration(seconds: 1));
        x!.accounts = [];
        async.elapse(const Duration(seconds: 5));

        expect(request.single, isA<AccountGoneException>(), reason: 'The refresh writes nothing for a deleted account');
      });
    });

    test('Should record the quota of an answer that comes after the timeout', () {
      fakeAsync((async) {
        install(
          ScriptedX(
            answer: (_, _) => Future.delayed(
              const Duration(seconds: 40),
              () => xResponse(200, remaining: 42, resetIn: const Duration(minutes: 15)),
            ),
          ),
        );
        sendInBackground(alice).timeout(requestTimeout).ignore();
        async.elapse(const Duration(seconds: 41));

        expect(x!.fetch.status.limitOf(aliceSearch, clock.now())?.remaining, 42,
            reason: 'X counted the request even though the refresh stopped waiting for it');
      });
    });
  });

  group('F57, F58: what the cards of the refresh need', () {
    test('Should tell the successes of X, and only them', () async {
      install(ScriptedX(answer: (uri, _) => uri.queryParameters['fail'] == null ? xResponse(200) : xResponse(503)));
      final told = <RequestSucceeded>[];
      final subscription = x!.fetch.successes.listen(told.add);
      addTearDown(subscription.cancel);

      await x!.fetch.get(searchUri.replace(queryParameters: {'fail': '1'}));
      await x!.fetch.get(searchUri);
      await pumpEventQueue();

      expect(told.map((success) => success.accountEndpoint), [aliceSearch], reason: 'Only the second search worked');
      expect(told.single.sent, 2, reason: 'A card goes only for a success sent after its failure');
    });

    test('Should say that X no longer accepts the session of the account', () async {
      install(ScriptedX(accounts: [alice], answer: (_, _) => xResponse(401)));

      await expectLater(
        x!.fetch.sendAs(alice, searchUri, RequestOrigin.gesture),
        throwsA(isA<SessionRejectedException>().having((error) => error.screenName, 'account', alice.screenName)),
        reason: 'The feed should offer to log in again, as the other pages do',
      );
    });

    test('Should send a request of the user with the account asked for', () async {
      install(ScriptedX(accounts: [alice, bob]));

      await x!.fetch.sendAs(bob, searchUri, RequestOrigin.gesture);

      expect(x!.sent.single.account, 'bob', reason: 'Retry sends with the account that failed');
    });

    test('Should send a gesture after a request of the user without waiting for the turn of the loop', () {
      fakeAsync((async) {
        install(ScriptedX(random: Random(8)));
        x!.fetch.get(Uri.https('x.com', '/i/api/graphql/q/UserByScreenName'));
        async.elapse(Duration.zero);
        x!.fetch.sendAs(alice, searchUri, RequestOrigin.gesture);
        async.elapse(Duration.zero);

        expect(x!.sent, hasLength(2), reason: 'Only two requests of the same type are spaced');
      });
    });

    test('Should not send with an account deleted meanwhile', () async {
      install(ScriptedX(accounts: [alice]));
      x!.accounts = [];

      await expectLater(x!.fetch.sendAs(alice, searchUri, RequestOrigin.gesture), throwsA(isA<AccountGoneException>()),
          reason: 'A deleted account sends nothing');
    });
  });

  test('Should set aside an account X says it suspended, even in an answer it calls a success', () async {
    const refusal = '{"errors":[{"message":"Closed gate (LatestTabSrpDenySuspendedUsers)"}]}';
    final x = ScriptedX(answer: (_, _) => xResponse(200, body: refusal));
    final successes = <RequestSucceeded>[];
    x.fetch.successes.listen(successes.add);
    final endpoint = AccountEndpoint(account: 'alice', endpoint: searchTimelinePath);

    await expectLater(
      x.fetch.sendAs(testAccount('alice'), Uri.https('x.com', searchTimelinePath), RequestOrigin.background),
      throwsA(isA<AccountSuspendedException>()),
      reason: 'The card names the account',
    );
    await pumpEventQueue();

    expect(
      x.fetch.status.isRefused(endpoint, loginId: testAccount('alice').id),
      isTrue,
      reason: 'The loop stops searching with it',
    );
    expect(successes, isEmpty, reason: 'A success would drop the card');
  });

  test('Should send no retry with an account out of credits', () async {
    install(ScriptedX(answer: (_, _) => xResponse(200, remaining: 0, resetIn: const Duration(minutes: 15))));
    await fetch();

    await expectLater(x!.fetch.sendAs(alice, searchUri, RequestOrigin.gesture), throwsA(isA<RateLimitedException>()),
        reason: 'X would answer 429');
    expect(x!.sent, hasLength(1), reason: 'Only the first search left');
  });
}
