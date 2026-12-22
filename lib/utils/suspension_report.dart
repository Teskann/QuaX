import 'dart:convert';

import 'package:quax/catcher/exceptions.dart';

/// A group of subscriptions, with the position of its tab on the home screen, from 1, or null without one.
typedef GroupStatistics = ({int subscriptions, int? tab});

/// The statistics on the use of QuaX that may tell why X suspended an account, in English, for the user to paste in a
/// public issue. They hold no name of an account, a group or a subscription.
String suspensionReport({
  required String version,
  required HttpException answer,
  required int accounts,
  required int subscriptions,
  required Iterable<GroupStatistics> groups,
}) {
  final biggestFirst = [...groups]..sort((a, b) => b.subscriptions.compareTo(a.subscriptions));
  return [
    '_Remove anything you do not want to share._',
    '',
    '- QuaX version: $version',
    '- Answer of X: ${answer.statusCode} `${_errorsOf(answer)}`',
    '- Accounts in QuaX: $accounts',
    '- Subscriptions: $subscriptions',
    '- Groups: ${groups.length}',
    for (final (index, group) in biggestFirst.indexed)
      '  - Group ${index + 1}: ${group.subscriptions} subscriptions${group.tab == null ? '' : ', on home tab ${group.tab}'}',
    '',
    '- Age of the X account: ',
    '- Follows imported from X, and when: ',
    '- Other apps or devices using the account: ',
  ].join('\n');
}

String _errorsOf(HttpException answer) => jsonEncode([
  // Nothing else is copied: the trace ids of X would tie the GitHub account of the user to the suspended one
  for (final error in answer.apiError?.errors ?? const <Map<String, dynamic>>[])
    {
      for (final key in const ['message', 'code'])
        if (error[key] != null) key: error[key],
    },
]);
