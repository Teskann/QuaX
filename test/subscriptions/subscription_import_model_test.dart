import 'package:flutter_test/flutter_test.dart';
import 'package:quax/subscriptions/subscription_import_model.dart';

import 'fake_importer.dart';

void main() {
  group('SubscriptionImportModel', () {
    test('Should import everything when the account follows fewer accounts than the limit', () async {
      final importer = FakeImporter(following: 3);
      final model = SubscriptionImportModel(importer);

      await model.prepare('me');

      expect(importer.requests, [('id-me', 3)], reason: 'Every followed account should be imported');
      expect(model.state, isA<ImportFinished>(), reason: 'The import should be over');
      expect((model.state as ImportFinished).imported, 3, reason: 'The summary should count every imported account');
    });

    test('Should let the user choose before importing more accounts than the limit', () async {
      final importer = FakeImporter(following: 600, limit: 300);
      final model = SubscriptionImportModel(importer);

      await model.prepare('me');

      expect(importer.requests, isEmpty, reason: 'Nothing should be imported until the user chose how much');
      final progress = model.state;
      expect(progress, isA<ImportTooLarge>(), reason: 'The user should be asked how many accounts to import');
      expect((progress as ImportTooLarge).limit, 300, reason: 'The recommended maximum should be offered');
    });

    test('Should keep the error when the size of the import cannot be read', () async {
      final model = SubscriptionImportModel(FakeImporter(error: StateError('offline')));

      await model.prepare('me');

      expect(model.error, isA<StateError>(), reason: 'The error should be shown so the user can retry');
      expect(model.isLoading, isFalse, reason: 'A failed import should not keep spinning');
      expect(model.canStart, isFalse, reason: 'The error should be shown in place of the choices');

      model.reset();

      expect(model.canStart, isTrue, reason: 'Retrying should offer the choices again');
    });
  });
}
