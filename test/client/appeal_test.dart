import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/appeal_webview.dart';
import 'package:quax/database/entities.dart';

Account _account(String? screenName) => Account(id: '$screenName', authHeader: '{}', screenName: screenName);

void main() {
  test('Should appeal with the session of the suspended account only', () {
    final accounts = [_account('bob'), _account(null), _account('Alice')];

    expect(accountNamed('alice', accounts)?.screenName, 'Alice', reason: 'X ignores the case of the names');
    expect(accountNamed('carol', accounts), isNull, reason: 'The account may have been deleted since');
    expect(accountNamed(null, accounts), isNull, reason: 'An unknown account must not match one without a name');
  });
}
