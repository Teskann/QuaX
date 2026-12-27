import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/subscriptions/subscription_importer.dart';

sealed class SubscriptionImportProgress {
  const SubscriptionImportProgress();
}

class ImportNotStarted extends SubscriptionImportProgress {
  const ImportNotStarted();
}

/// The account follows more accounts than QuaX can load without being rate limited, so the user picks how many.
class ImportTooLarge extends SubscriptionImportProgress {
  final String screenName;
  final String userId;
  final int count;
  final int limit;

  const ImportTooLarge(this.screenName, this.userId, this.count, this.limit);
}

class Importing extends SubscriptionImportProgress {
  final int imported;

  const Importing(this.imported);
}

class ImportFinished extends SubscriptionImportProgress {
  final int imported;

  const ImportFinished(this.imported);
}

class SubscriptionImportModel extends Store<SubscriptionImportProgress> {
  final SubscriptionImporter importer;

  SubscriptionImportModel(this.importer) : super(const ImportNotStarted());

  /// Whether the import is fetching the size of the account or importing it.
  bool get isRunning => triple.error == null && (isLoading || state is Importing);

  bool get canStart => triple.error == null && !isLoading && state is ImportNotStarted;

  /// Imports everything [screenName] follows, unless it is too much and the user has to choose first.
  Future<void> prepare(String screenName) async {
    setLoading(true);
    try {
      final size = await importer.size(screenName);
      if (size.exceedsLimit) {
        update(ImportTooLarge(screenName, size.userId, size.count!, size.limit));
        return;
      }
      await start(size.userId, size.count ?? 1 << 31);
    } catch (e) {
      setError(e);
    }
  }

  Future<void> start(String userId, int maxCount) async {
    update(const Importing(0));
    try {
      await for (final imported in importer.import(userId, maxCount)) {
        update(Importing(imported));
      }
      final progress = state;
      update(ImportFinished(progress is Importing ? progress.imported : 0));
    } catch (e) {
      setError(e);
    }
  }

  void reset() => update(const ImportNotStarted(), force: true);
}
