import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/utils/suspension_report.dart';

String reportOf(HttpException answer, {List<GroupStatistics> groups = const []}) =>
    suspensionReport(version: '4.24.5', answer: answer, accounts: 1, subscriptions: 70, groups: groups);

void main() {
  final refusal = HttpException(Response('{"errors":[{"message":"Your account is suspended.","code":64}]}', 403));

  test('Should give the numbers that may tell why X suspended the account', () {
    final report = reportOf(refusal, groups: [(subscriptions: 5, tab: null), (subscriptions: 45, tab: 2)]);

    expect(report, contains('- Subscriptions: 70\n- Groups: 2\n'), reason: 'They set how much is asked to X');
    expect(report, contains('- Group 1: 45 subscriptions, on home tab 2\n  - Group 2: 5 subscriptions\n'),
        reason: 'Biggest first, as the order of the names would say something about them');
  });

  test('Should hold what X answered', () {
    expect(reportOf(refusal), contains('403 `[{"message":"Your account is suspended.","code":64}]`'),
        reason: 'X refuses suspended accounts in several ways');
  });

  test('Should leave out what an answer holds besides the errors', () {
    final answer = HttpException(Response(
        '{"data":{"post":"private"},"errors":[{"message":"refused","tracing":{"trace_id":"abc123"},'
        '"extensions":{"tracing":{"trace_id":"abc123"}}}]}',
        200));

    expect(reportOf(answer), contains('200 `[{"message":"refused"}]`'), reason: 'This says why X refused');
    expect(reportOf(answer), isNot(contains('private')), reason: 'The issue is public');
    expect(reportOf(answer), isNot(contains('abc123')),
        reason: 'X could tie the GitHub account to the suspended one with its trace id');
  });
}
