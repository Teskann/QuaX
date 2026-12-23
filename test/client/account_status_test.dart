import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/account_status.dart';
import 'package:quax/client/account_endpoint_status.dart';

void main() {
  setUp(AccountStatusTracker.forget);

  const search = AccountEndpoint(account: 'alice', endpoint: '/Search');
  const profile = AccountEndpoint(account: 'alice', endpoint: '/Profile');

  test('Should keep the account suspended when only another endpoint answers', () {
    AccountStatusTracker.recordRefusal(search, AccountStatus.suspended);
    AccountStatusTracker.recordAnswer(profile);

    expect(AccountStatusTracker.of('alice'), AccountStatus.suspended, reason: 'Its searches still fail');
  });

  test('Should clear the suspension once the endpoint answers again', () {
    AccountStatusTracker.recordRefusal(search, AccountStatus.suspended);
    AccountStatusTracker.recordAnswer(search);

    expect(AccountStatusTracker.of('alice'), isNull, reason: 'X lifts a suspension after an appeal');
  });

  test('Should clear an expired session once any endpoint answers', () {
    AccountStatusTracker.recordRefusal(search, AccountStatus.sessionExpired);
    AccountStatusTracker.recordAnswer(profile);

    expect(AccountStatusTracker.of('alice'), isNull, reason: 'An expired session would get no answer at all');
  });

  test('Should tell the suspension rather than the expired session', () {
    AccountStatusTracker.recordRefusal(profile, AccountStatus.sessionExpired);
    AccountStatusTracker.recordRefusal(search, AccountStatus.suspended);

    expect(AccountStatusTracker.of('alice'), AccountStatus.suspended, reason: 'Logging in again would not lift it');
  });

  test('Should not mark the other accounts', () {
    AccountStatusTracker.recordRefusal(search, AccountStatus.suspended);

    expect(AccountStatusTracker.of('bob'), isNull, reason: 'X refused alice only');
  });
}
