import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/account_endpoint_status.dart';
import 'package:quax/client/account_selector.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client_regular_account.dart';
import 'package:quax/client/client_unauthenticated.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/utils/iterables.dart';

typedef SendToX = Future<http.Response> Function(Uri uri, {Map<String, String>? headers, Account? account});

const Duration requestTimeout = Duration(seconds: 30);

/// The time of the app: the clock at launch, then a stopwatch, so it never jumps.
DateTime appTime() => _launch.add(_sinceLaunch.elapsed);

final _launch = clock.now();
final _sinceLaunch = Stopwatch()..start();

/// Sends the requests of `Twitter` to X, at a human pace, with an account that has credits left.
class RegulatedFetch {
  static final log = Logger('RegulatedFetch');

  static RegulatedFetch _instance = RegulatedFetch(
    accounts: getAccounts,
    send: _sendToX,
    regulator: RequestRegulator(Random()),
    now: appTime,
  );

  static RegulatedFetch get instance => _instance;

  @visibleForTesting
  static set instance(RegulatedFetch fetch) => _instance = fetch;

  final Future<List<Account>> Function() accounts;
  final SendToX send;
  final RequestRegulator regulator;
  final AccountEndpointStatus status;
  final DateTime Function() now;
  int _sent = 0;

  RegulatedFetch({
    required this.accounts,
    required this.send,
    required this.regulator,
    required this.now,
    AccountEndpointStatus? status,
  }) : status = status ?? AccountEndpointStatus();

  Future<http.Response> get(Uri uri, {Map<String, String>? headers, Duration? timeout}) async {
    final request = _Request(uri, headers, timeout ?? requestTimeout);
    if (mockXServer.isNotEmpty) {
      return http
          .get(Uri.parse('$mockXServer/${uri.host}${uri.path}').replace(query: uri.hasQuery ? uri.query : null))
          .timeout(request.timeout);
    }
    if ((await accounts()).isEmpty) {
      return _sendAsGuest(request);
    }
    final tried = <String>{};
    for (
      var account = await _nextAccount(request, tried);
      account != null;
      account = await _nextAccount(request, tried)
    ) {
      final response = await _sendWith(account, request);
      final saved = await _saved(account) != null;
      if (response.statusCode == 401 && saved) {
        throw SessionRejectedException(account.screenName);
      }
      if (response.statusCode != 429 && response.statusCode != 401) {
        return response;
      }
    }
    if ((await accounts()).isEmpty) {
      return _sendAsGuest(request);
    }
    throw RateLimitedException(await _earliestReset(request.endpoint));
  }

  Future<Account?> _nextAccount(_Request request, Set<String> tried) async {
    while (true) {
      final now = this.now();
      final account = _selector(await accounts(), request, now).pick(tried: tried);
      if (account == null) {
        return null;
      }
      await _waitUntil(regulator.reserve(request.of(account), RequestOrigin.user, now));
      final stillSaved = await _saved(account);
      if (stillSaved != null && await _isStillInPool(stillSaved, request, tried)) {
        // A new login during the wait gives the account a new id
        tried.addAll({account.id, stillSaved.id});
        return stillSaved;
      }
    }
  }

  AccountSelector _selector(List<Account> saved, _Request request, DateTime now) => AccountSelector(
    saved,
    hasCredit: (account) => status.hasCredit(request.of(account), now),
    isRefused: (account) => status.isRefused(request.of(account), loginId: account.id),
  );

  /// Whether [account] would still be picked after its wait.
  Future<bool> _isStillInPool(Account account, _Request request, Set<String> tried) async =>
      _selector(await accounts(), request, now()).pool(tried: tried).any((saved) => saved.id == account.id);

  Future<Account?> _saved(Account account) async =>
      (await accounts()).firstWhereOrNull((saved) => accountKey(saved) == accountKey(account));

  Future<http.Response> _sendWith(Account account, _Request request) async {
    final accountEndpoint = request.of(account);
    status.consume(accountEndpoint, now());
    final sent = ++_sent;
    final response = await send(request.uri, headers: request.headers, account: account).timeout(request.timeout);
    // It would bring back a deleted account
    if (await _saved(account) != null) {
      status.record(accountEndpoint, response, sent: sent, now: now(), loginId: account.id);
    }
    return response;
  }

  Future<http.Response> _sendAsGuest(_Request request) async {
    final guest = AccountEndpoint(account: guestKey, endpoint: request.endpoint);
    await _waitUntil(regulator.reserve(guest, RequestOrigin.user, now()));
    final response = await send(request.uri, headers: request.headers).timeout(request.timeout);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    throw NoAccountAvailableException();
  }

  Future<void> _waitUntil(DateTime start) async {
    final wait = start.difference(now());
    if (wait > Duration.zero) {
      await Future.delayed(wait);
    }
  }

  Future<DateTime?> _earliestReset(String endpoint) async => status.earliestReset(
    (await accounts()).map((account) => AccountEndpoint(account: accountKey(account), endpoint: endpoint)),
    now(),
  );
}

class _Request {
  final Uri uri;
  final Map<String, String>? headers;
  final Duration timeout;

  _Request(this.uri, this.headers, this.timeout);

  String get endpoint => uri.path;

  AccountEndpoint of(Account account) => AccountEndpoint(account: accountKey(account), endpoint: endpoint);
}

Future<http.Response> _sendToX(Uri uri, {Map<String, String>? headers, Account? account}) => account == null
    ? fetchUnauthenticated(uri, headers: headers, log: RegulatedFetch.log)
    : XRegularAccount().fetch(
        uri,
        headers: headers,
        log: RegulatedFetch.log,
        authHeader: json.decode(account.authHeader),
      );
