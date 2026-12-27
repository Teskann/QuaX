import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/onboarding/_page.dart';
import 'package:quax/onboarding/onboarding_model.dart';
import 'package:quax/subscriptions/_other_account_import.dart';
import 'package:quax/subscriptions/subscription_import_model.dart';

class OtherAccountStep extends StatelessWidget {
  final OnboardingModel model;
  final SubscriptionImportModel importModel;

  const OtherAccountStep({super.key, required this.model, required this.importModel});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return OtherAccountImport(
      importModel: importModel,
      finishedAction: FilledButton(onPressed: () => model.goTo(OnboardingStep.updates), child: Text(l10n.next)),
      pageBuilder: ({required busy, required content, required action}) => OnboardingPage(
        model: model,
        busy: busy,
        title: l10n.onboarding_import_from_another_account,
        text: Text(l10n.import_subscriptions_intro),
        content: content,
        actions: [action],
      ),
    );
  }
}
