import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_status.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/database/entities.dart';

import 'fresh_accounts.dart';

const _transactionFixtures = 'test/fixtures/XClientTransactionId';

const _suspended = {
  'errors': [
    {'code': 64, 'message': 'Your account is suspended and is not permitted to access this feature.'},
  ],
};
const _refusedSearch = {
  'errors': [
    {'message': 'InvalidArgument: ProductDisabled: Closed gate (LatestTabSrpDenySuspendedUsers)'},
  ],
  'data': <String, dynamic>{},
};
const _anotherSuspendedUser = {
  'data': {
    'user': {
      'result': {'__typename': 'UserUnavailable', 'reason': 'Suspended'},
    },
  },
};

http.Response _json(int status, Map<String, dynamic> body) => http.Response(jsonEncode(body), status);

/// Runs [request] while X gives [answer], and the files that sign the requests as recorded.
Future<T> _answeredWith<T>(http.Response answer, Future<T> Function() request) {
  final files = jsonDecode(File('$_transactionFixtures/sources.json').readAsStringSync()) as Map<String, dynamic>;
  return http.runWithClient(
    request,
    () => MockClient((sent) async {
      final file = files['${sent.url}'];
      return file == null ? answer : http.Response.bytes(File('$_transactionFixtures/$file').readAsBytesSync(), 200);
    }),
  );
}

Matcher _suspensionOf(String? screenName, String message) => throwsA(
  isA<AccountSuspendedException>()
      .having((error) => error.account.screenName, 'screenName', screenName)
      .having((error) => '$error', 'text', contains(message)),
);

void main() {
  useFreshAccounts();
  setUp(AccountStatusTracker.forget);

  Future<void> logIn(String? screenName) =>
      saveAccount(Account(id: 'csrf-$screenName', screenName: screenName, authHeader: '{}'));

  test('Should name the account that asked when X answers 403 because it is suspended', () async {
    await logIn('alice');

    await expectLater(
      _answeredWith(_json(403, _suspended), () => Twitter.getProfileByScreenName('flutterdev')),
      _suspensionOf('alice', 'Your account is suspended'),
      reason: 'The card names the account, and the report holds what X answered',
    );
  });

  test('Should name the account that asked when X refuses its search because it is suspended', () async {
    await logIn('alice');

    await expectLater(
      _answeredWith(_json(200, _refusedSearch), () => Twitter.searchTweets('from:flutterdev')),
      _suspensionOf('alice', 'DenySuspendedUsers'),
      reason: 'X answers 200 to a search it refuses, so the status does not tell',
    );
  });

  test('Should remember which account X refused, and why', () async {
    await logIn('alice');

    await _answeredWith(_json(200, _refusedSearch), () => Twitter.searchTweets('from:flutterdev'))
        .then<void>((_) {}, onError: (_) {});
    expect(AccountStatusTracker.of('csrf-alice'), AccountStatus.suspended, reason: 'The page of the accounts shows it');

    AccountStatusTracker.forget();
    await _answeredWith(_json(401, {}), () => Twitter.getProfileByScreenName('flutterdev'))
        .then<void>((_) {}, onError: (_) {});
    expect(AccountStatusTracker.of('csrf-alice'), AccountStatus.sessionExpired, reason: 'Only a new login fixes it');

    await _answeredWith(_json(200, _anotherSuspendedUser), () => Twitter.getProfileByScreenName('flutterdev'))
        .then<void>((_) {}, onError: (_) {});
    expect(AccountStatusTracker.of('csrf-alice'), isNull, reason: 'X answers the account again');
  });

  test('Should still tell the suspension of an account saved without its name', () async {
    await logIn(null);

    await expectLater(
      _answeredWith(_json(403, _suspended), () => Twitter.searchTweets('from:flutterdev')),
      _suspensionOf(null, 'Your account is suspended'),
      reason: 'The card then says it without a name',
    );
  });

  test('Should not take the page of another suspended user for a suspension of the account', () async {
    await logIn('alice');

    await expectLater(
      _answeredWith(_json(200, _anotherSuspendedUser), () => Twitter.getProfileByScreenName('bob')),
      throwsA(isA<TwitterError>().having((error) => error.code, 'code', 63)),
      reason: 'Only the user shown is suspended, the account still works',
    );
  });

  group('isSuspension', () {
    bool suspends(int status, Map<String, dynamic> body) => isSuspension(HttpException(_json(status, body)));

    test('Should not take another refusal for a suspension', () {
      final forbidden = {
        'errors': [
          {'code': 200, 'message': 'Forbidden.'},
        ],
      };

      expect(suspends(403, forbidden), isFalse, reason: 'X refuses requests for other reasons');
      expect(isSuspension(HttpException(http.Response('<html>Blocked</html>', 403))), isFalse,
          reason: 'A web page tells nothing about the account');
    });

    test('Should not take the code of another suspended user for a suspension', () {
      final otherUser = {
        'errors': [
          {'code': 63, 'message': 'User has been suspended.'},
        ],
      };

      expect(suspends(403, otherUser), isFalse, reason: 'The code 63 is about the user of the page');
      expect(suspends(200, otherUser), isFalse, reason: 'The code 63 is about the user of the page');
    });

    test('Should not take a post that quotes the error for a suspension', () {
      final post = {
        'data': {'full_text': 'What is LatestTabSrpDenySuspendedUsers?'},
      };

      expect(suspends(200, post), isFalse, reason: 'Only the errors of X tell about the account');
    });
  });
}
