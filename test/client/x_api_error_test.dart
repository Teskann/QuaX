import 'package:flutter_test/flutter_test.dart';
import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/client.dart';

import '../fixtures.dart';

/// A recorded search page to which X added an error.
Map<String, dynamic> _tweetsWithAnError() =>
    withXError(fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true).body, internalXError);

void main() {
  group('parseSearchTimeline', () {
    test('Should keep the tweets X sent along with an error, and the error with them', () {
      final body = _tweetsWithAnError();

      final status = Twitter.parseSearchTimeline(body);

      expect(status.chains, isNotEmpty, reason: 'The tweets X sent should still be shown');
      expect(status.error?.message, 'Dependency: Unspecified', reason: 'The error should come along to be shown too');
    });

    test('Should not carry any error when X listed none', () {
      final status =
          Twitter.parseSearchTimeline(fixture('SearchTimeline', 'from-flutterdev-filter-links', unstable: true).body);

      expect(status.error, isNull, reason: 'A plain answer of X has nothing to warn about');
    });
  });

  group('XApiError', () {
    test('Should keep every error X listed, with all their fields', () {
      final body = _tweetsWithAnError();
      expect(XApiError.fromBody(body)?.errors, body['errors'],
          reason: 'Bug reports need every field X gave, not only the message');
    });

    test('Should tell a search X refused to run from any other error of X', () {
      final refused = XApiError('', kind: 'Validation', path: ['search_by_raw_query', 'search_timeline']);
      final otherValidation = XApiError('', kind: 'Validation', path: ['user', 'result']);
      final otherKind = XApiError('', kind: 'Operational', path: ['search_by_raw_query', 'search_timeline']);

      expect(refused.isRejectedSearch, isTrue, reason: 'X refused the search query itself');
      expect(otherValidation.isRejectedSearch, isFalse,
          reason: 'A request QuaX builds alone that X refuses is a bug of QuaX, not a search to change');
      expect(otherKind.isRejectedSearch, isFalse, reason: 'Only a refusal of the query says the search is at fault');
    });
  });
}
