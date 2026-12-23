import 'dart:convert';
import 'dart:io' show Cookie;

import 'package:flutter/foundation.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_status.dart';
import 'package:quax/client/client.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/user.dart';

const _sessionCookies = {"guest_id", "gt", "att", "auth_token", "ct0"};

// The user asked for is suspended, or the account that asks: here, they are the same
const _suspensionCodes = {63, 64};

// X sets twid to "u=<id>", URL encoded, for the account logged in
final _twidUserId = RegExp(r'u=(\d+)');

/// The account that the cookies of the login page log in, with the profile X gives for it. It has no name when X
/// suspended it.
Future<Account> accountOf(List<Cookie> cookies) async {
  final csrfToken = _valueOf(cookies, 'ct0');
  final userId = userIdOf(cookies);
  if (csrfToken == null || userId == null) {
    throw StateError('The login page has no ct0 or twid cookie');
  }
  final authHeader = authHeaderOf(cookies, csrfToken);
  final user = await _profileOf(userId, authHeader);
  if (user == null) {
    AccountStatusTracker.recordRefusal(
      AccountEndpoint(account: csrfToken, endpoint: 'login'),
      AccountStatus.suspended,
    );
  }
  return Account(
    id: csrfToken,
    authHeader: jsonEncode(authHeader),
    screenName: user?.screenName,
    name: user?.name,
    pictureUrl: user?.profileImageUrlHttps,
    userId: userId,
  );
}

/// Asks X for the profile of [userId], the account that logs in. Null when X suspended it.
Future<UserWithExtra?> _profileOf(String userId, Map<String, String> authHeader) async {
  try {
    // The home page of X does not always hold the screen name
    final user = (await Twitter.getProfileByIdWithAuthHeader(userId, authHeader)).user;
    if (user.screenName?.isNotEmpty ?? false) return user;
  } on HttpException catch (error) {
    if (isSuspension(error)) return null;
    rethrow;
  } on TwitterError catch (error) {
    if (_suspensionCodes.contains(error.code)) return null;
    rethrow;
  }
  throw StateError('X gave no screen name for the account that logged in');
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

String? _valueOf(Iterable<Cookie> cookies, String name) =>
    cookies.where((cookie) => cookie.name == name).firstOrNull?.value;
