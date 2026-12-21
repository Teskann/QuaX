import 'dart:async';
import 'dart:io' show HttpDate;
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:http/http.dart' as http;
import 'package:quax/client/regulated_fetch.dart';
import 'package:quax/client/request_regulator.dart';
import 'package:quax/database/entities.dart';

class SentRequest {
  final Uri uri;
  final DateTime at;

  final String? account;

  SentRequest(this.uri, this.at, this.account);

  String get operation => uri.pathSegments.last;
}

typedef XAnswer = FutureOr<http.Response> Function(Uri uri, Account? account);

Account testAccount(String screenName) => Account(id: 'csrf-$screenName', authHeader: '{}', screenName: screenName);

http.Response xResponse(int statusCode, {String body = '{}', int? remaining, Duration? resetIn}) {
  final now = clock.now();
  final reset = resetIn == null ? null : now.add(resetIn).millisecondsSinceEpoch ~/ 1000;
  return http.Response(
    body,
    statusCode,
    headers: {
      'content-type': 'application/json',
      'date': HttpDate.format(now),
      if (remaining != null) 'x-rate-limit-remaining': '$remaining',
      if (reset != null) 'x-rate-limit-reset': '$reset',
    },
  );
}

/// Stands in for X behind [RegulatedFetch], and notes the requests it gets.
class ScriptedX {
  final List<SentRequest> sent = [];
  List<Account> accounts;
  XAnswer answer;
  late final RegulatedFetch fetch;
  RegulatedFetch? _replaced;

  ScriptedX({List<Account>? accounts, XAnswer? answer, Random? random, DateTime Function()? now})
    : accounts = accounts ?? [testAccount('alice')],
      answer = answer ?? ((_, _) => xResponse(200)) {
    fetch = RegulatedFetch(
      accounts: () async => this.accounts,
      send: _send,
      // Without a random, nothing waits
      regulator: random == null ? RequestRegulator.unthrottled() : RequestRegulator(random),
      now: now ?? clock.now,
    );
  }

  void install() {
    _replaced = RegulatedFetch.instance;
    RegulatedFetch.instance = fetch;
  }

  void uninstall() => RegulatedFetch.instance = _replaced!;

  Future<http.Response> _send(Uri uri, {Map<String, String>? headers, Account? account}) async {
    sent.add(SentRequest(uri, clock.now(), account?.screenName));
    return answer(uri, account);
  }
}
