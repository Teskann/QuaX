import 'package:flutter_test/flutter_test.dart';
import 'package:quax/ui/back_interceptors.dart';

void main() {
  test('Should keep the back button of a page built again before the old one is gone', () {
    final interceptors = BackInterceptors()..shownPage = 'saved';
    bool old() => false;
    bool current() => true;

    interceptors.add('saved', old);
    interceptors.add('saved', current);
    interceptors.remove('saved', old);
    expect(interceptors.handleBack(), isTrue, reason: 'Moving a home page builds the new one first');

    interceptors.remove('saved', current);
    expect(interceptors.handleBack(), isFalse, reason: 'The page is gone');
  });
}
