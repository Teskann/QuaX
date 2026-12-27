import 'package:flutter_test/flutter_test.dart';
import 'package:quax/main.dart';

void main() {
  test('Should offer only the releases newer than the installed version', () {
    expect(isUpdate('v5.0.0', installed: '4.24.5'), isTrue, reason: 'The release is newer');
    expect(isUpdate('v5.0.0', installed: '5.0.0'), isFalse, reason: 'The release is already installed');
    expect(isUpdate('v4.24.5', installed: '5.0.0-beta-1'), isFalse, reason: 'A beta is newer than the last release');
    expect(isUpdate('v5.0.0', installed: '5.0.0-beta-1'), isTrue, reason: 'A beta ends with its release');
  });
}
