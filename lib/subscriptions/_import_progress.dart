import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/subscriptions/subscription_import_model.dart';
import 'package:quax/ui/errors.dart';

/// What an import shows once started: how many accounts to import when there are too many, its progress, its end or
/// its error.
class ImportProgress extends StatelessWidget {
  final SubscriptionImportModel importModel;

  const ImportProgress(this.importModel, {super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    // Read from the triple, as a store keeps its last error once it is reset
    final error = importModel.triple.error;
    if (error != null) {
      return ErrorCard(
        error: error,
        stackTrace: null,
        prefix: (l10n) => l10n.unable_to_import,
        onRetry: importModel.reset,
      );
    }
    return switch (importModel.state) {
      ImportNotStarted() => const SizedBox.shrink(),
      ImportTooLarge progress => _tooLarge(l10n, progress),
      Importing(:final imported) => _status(
        context,
        Icons.downloading,
        l10n.imported_snapshot_data_users_so_far(imported.toString()),
      ),
      ImportFinished(:final imported) => _status(context, Icons.check_circle, l10n.subscriptions_imported(imported)),
    };
  }

  Widget _tooLarge(L10n l10n, ImportTooLarge progress) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          l10n.import_too_many_subscriptions_warning(progress.count.toString(), progress.limit.toString()),
        ),
      ),
      FilledButton(
        onPressed: () => importModel.start(progress.userId, progress.limit),
        child: Text(l10n.import_count_subscriptions(progress.limit)),
      ),
      FilledButton.tonal(
        onPressed: () => importModel.start(progress.userId, progress.count),
        child: Text(l10n.import_count_subscriptions(progress.count)),
      ),
      TextButton(onPressed: importModel.reset, child: Text(l10n.cancel)),
    ],
  );

  Widget _status(BuildContext context, IconData icon, String text) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, size: 36, color: Theme.of(context).colorScheme.primary),
    title: Text(text),
  );
}
