import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';

final _log = Logger('login_session');

const _sessionCookies = {"guest_id", "gt", "att", "auth_token", "ct0"};

// X sets twid to "u=<id>", URL encoded, for the account logged in
final _twidUserId = RegExp(r'u=(\d+)');

/// The account that the cookies of the login page log in, once X told its screen name. Null, and logged, otherwise.
Future<Account?> accountOf(List<Cookie> cookies) async {
  final csrfToken = _valueOf(cookies, 'ct0');
  final userId = userIdOf(cookies);
  if (csrfToken == null || userId == null) {
    _log.warning('The login page has no ct0 or twid cookie');
    return null;
  }
  final authHeader = authHeaderOf(cookies, csrfToken);
  final screenName = await _fetchScreenName(userId, authHeader);
  return screenName == null ? null : Account(id: csrfToken, screenName: screenName, authHeader: jsonEncode(authHeader));
}

@visibleForTesting
String? userIdOf(Iterable<Cookie> cookies) {
  final twid = _valueOf(cookies, 'twid');
  try {
    return twid == null ? null : _twidUserId.firstMatch(Uri.decodeComponent(twid))?.group(1);
  } on ArgumentError {
    return null;
  }
}

@visibleForTesting
Map<String, String> authHeaderOf(Iterable<Cookie> cookies, String csrfToken) => {
  "cookie": cookies
      .where((cookie) => _sessionCookies.contains(cookie.name))
      .map((cookie) => '${cookie.name}=${cookie.value}')
      .join(";"),
  "authorization": bearerToken,
  "x-csrf-token": csrfToken,
};

List<Cookie> sessionCookiesOf(Account account) {
  final headers = jsonDecode(account.authHeader as String) as Map<String, dynamic>;
  // Older accounts saved a "Cookie" header
  final header = headers['cookie'] ?? headers['Cookie'] ?? '';
  return '$header'.split(';').map((pair) => pair.trim()).where((pair) => pair.contains('=')).map((pair) {
    final separator = pair.indexOf('=');
    return Cookie(pair.substring(0, separator), pair.substring(separator + 1))
      ..domain = '.x.com'
      ..path = '/'
      ..secure = true
      // As X sets them: its pages read the others, but no script should read what logs in
      ..httpOnly = pair.startsWith('auth_token=');
  }).toList();
}

/// Asks X for the screen name of [userId], which its home page no longer always holds.
Future<String?> _fetchScreenName(String userId, Map<String, String> authHeader) async {
  try {
    final screenName = (await Twitter.getProfileByIdWithAuthHeader(userId, authHeader)).user.screenName;
    return screenName == null || screenName.isEmpty ? null : screenName;
  } catch (error, stackTrace) {
    _log.severe('Could not fetch the screen name of the account that logged in', error, stackTrace);
    return null;
  }
}

String? _valueOf(Iterable<Cookie> cookies, String name) =>
    cookies.where((cookie) => cookie.name == name).firstOrNull?.value;
