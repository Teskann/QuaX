import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/subscriptions/_import_choices.dart';
import 'package:quax/subscriptions/_import_progress.dart';
import 'package:quax/subscriptions/_other_account_import.dart';
import 'package:quax/subscriptions/subscription_import_model.dart';
import 'package:quax/subscriptions/subscription_importer.dart';
import 'package:quax/ui/busy_bar.dart';
import 'package:quax/ui/stacked_buttons.dart';

/// Imports the subscriptions of an account logged in, or of any other. Starts at once when given a [screenName].
class SubscriptionImportScreen extends StatefulWidget {
  final String? screenName;

  const SubscriptionImportScreen({super.key, this.screenName});

  @override
  State<SubscriptionImportScreen> createState() => _SubscriptionImportScreenState();
}

class _SubscriptionImportScreenState extends State<SubscriptionImportScreen> {
  // Not destroyed with the page, as an import under way goes on after the user left
  late final _importModel = SubscriptionImportModel(SubscriptionImporter.of(context));

  @override
  void initState() {
    super.initState();
    if (widget.screenName case final screenName?) _importModel.prepare(screenName);
  }

  Future<void> _openOtherAccount() async {
    final finished = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const _OtherAccountImportScreen()),
    );
    if (finished == true && mounted) Navigator.pop(context);
  }

  Widget _choices() =>
      ImportChoices(accounts: knownAccounts, onImport: _importModel.prepare, onOtherAccount: _openOtherAccount);

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return TripleBuilder<SubscriptionImportModel, SubscriptionImportProgress>(
      store: _importModel,
      builder: (context, _) => _ImportPage(
        busy: _importModel.isRunning,
        title: l10n.import_subscriptions,
        text: l10n.onboarding_import_text,
        content: [_importModel.canStart ? _choices() : ImportProgress(_importModel)],
        action: _importModel.state is ImportFinished
            ? FilledButton(onPressed: () => Navigator.pop(context), child: Text(l10n.finish))
            : null,
      ),
    );
  }
}

class _OtherAccountImportScreen extends StatefulWidget {
  const _OtherAccountImportScreen();

  @override
  State<_OtherAccountImportScreen> createState() => _OtherAccountImportScreenState();
}

class _OtherAccountImportScreenState extends State<_OtherAccountImportScreen> {
  // Not destroyed with the page, as an import under way goes on after the user left
  late final _importModel = SubscriptionImportModel(SubscriptionImporter.of(context));

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return OtherAccountImport(
      importModel: _importModel,
      finishedAction: FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.finish)),
      pageBuilder: ({required busy, required content, required action}) => _ImportPage(
        busy: busy,
        title: l10n.import_another_account,
        text: l10n.import_subscriptions_intro,
        content: content,
        action: action,
      ),
    );
  }
}

class _ImportPage extends StatelessWidget {
  final bool busy;
  final String title;
  final String text;
  final List<Widget> content;
  final Widget? action;

  const _ImportPage({
    required this.busy,
    required this.title,
    required this.text,
    required this.content,
    required this.action,
  });

  Widget _body(BuildContext context) => Column(
    children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              text,
              style: TextStyle(fontSize: 16, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            ...content,
          ],
        ),
      ),
      if (action case final action?)
        Padding(padding: const EdgeInsets.all(16), child: StackedButtons(children: [action])),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Column(
        children: [
          BusyBar(busy: busy),
          Expanded(
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: _body(context)),
          ),
        ],
      ),
    ),
  );
}
