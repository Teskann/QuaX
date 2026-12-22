import 'dart:convert';
import 'dart:io' show Cookie;

import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/login_session.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';

void main() {
  group('userIdOf', () {
    test('Should read the id of the account from the twid cookie', () {
      final cookies = [Cookie('ct0', 'abc'), Cookie('twid', 'u%3D1234567890'), Cookie('auth_token', 'def')];

      expect(userIdOf(cookies), '1234567890', reason: 'X is asked for the screen name of this id, so login needs it');
    });

    test('Should read the id from a twid cookie in quotes', () {
      expect(userIdOf([Cookie('twid', '"u=42"')]), '42', reason: 'X writes twid in quotes, some WebViews keep them');
    });

    test('Should find no id without a twid cookie', () {
      expect(userIdOf([Cookie('ct0', 'abc')]), isNull, reason: 'the login is not over until X sets twid');
    });

    test('Should find no id in a twid cookie of another shape', () {
      expect(userIdOf([Cookie('twid', 'abc')]), isNull, reason: 'only u=<digits> is an id');
    });

    test('Should find no id in a twid cookie that is not well encoded', () {
      expect(userIdOf([Cookie('twid', 'u%3')]), isNull, reason: 'a broken cookie must not crash the login page');
    });
  });

  group('authHeaderOf', () {
    final cookies = [Cookie('ct0', 'abc'), Cookie('twid', 'u%3D1'), Cookie('auth_token', 'def'), Cookie('lang', 'en')];

    test('Should send only the session cookies to X', () {
      expect(authHeaderOf(cookies, 'abc')['cookie'], 'ct0=abc;auth_token=def', reason: 'X needs no other cookie');
    });

    test('Should send the CSRF token and the bearer token', () {
      final header = authHeaderOf(cookies, 'abc');

      expect(header['x-csrf-token'], 'abc', reason: 'X rejects a logged-in request without its CSRF token');
      expect(header['authorization'], bearerToken, reason: 'X rejects a request without the bearer token');
    });
  });

  group('sessionCookiesOf', () {
    final cookies = [Cookie('ct0', 'abc'), Cookie('auth_token', 'def'), Cookie('guest_id', 'v1%3A17')];
    final account = Account(id: 'abc', screenName: 'alice', authHeader: jsonEncode(authHeaderOf(cookies, 'abc')));

    test('Should give back the cookies of the session saved with the account', () {
      expect(
        {for (final cookie in sessionCookiesOf(account)) cookie.name: cookie.value},
        {'ct0': 'abc', 'auth_token': 'def', 'guest_id': 'v1%3A17'},
        reason: 'The page of the appeal opens logged in with the suspended account',
      );
    });

    test('Should send them as X does', () {
      final [ct0, authToken, _] = sessionCookiesOf(account);

      expect((ct0.domain, ct0.secure), ('.x.com', true), reason: 'No other site may see the session');
      expect((ct0.httpOnly, authToken.httpOnly), (false, true), reason: 'The scripts of X need ct0, and only it');
    });

    test('Should read the session of an account saved by an older version', () {
      final older = Account(id: 'abc', screenName: 'alice', authHeader: jsonEncode({'Cookie': 'auth_token=def'}));

      expect(sessionCookiesOf(older).single.value, 'def', reason: 'It named the header with a capital letter');
    });

    test('Should give no cookie for an account without session', () {
      final empty = Account(id: 'abc', screenName: 'alice', authHeader: '{}');

      expect(sessionCookiesOf(empty), isEmpty, reason: 'The page then asks to log in');
    });
  });
}
