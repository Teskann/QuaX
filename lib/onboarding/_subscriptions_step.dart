import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/onboarding/_page.dart';
import 'package:quax/onboarding/onboarding_model.dart';
import 'package:quax/subscriptions/_import_choices.dart';
import 'package:quax/subscriptions/_import_progress.dart';
import 'package:quax/subscriptions/subscription_import_model.dart';

class SubscriptionsStep extends StatelessWidget {
  final OnboardingModel model;
  final SubscriptionImportModel importModel;

  final Account? account;

  const SubscriptionsStep({super.key, required this.model, required this.importModel, this.account});

  Widget _next(L10n l10n) {
    void next() => model.goTo(OnboardingStep.updates);
    return importModel.state is ImportFinished
        ? FilledButton(onPressed: next, child: Text(l10n.next))
        : FilledButton.tonal(onPressed: importModel.isRunning ? null : next, child: Text(l10n.skip));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return TripleBuilder<SubscriptionImportModel, SubscriptionImportProgress>(
      store: importModel,
      builder: (context, _) {
        return OnboardingPage(
          model: model,
          busy: importModel.isRunning,
          title: l10n.import_subscriptions,
          text: Text(l10n.onboarding_import_text),
          content: [
            if (importModel.canStart)
              ImportChoices(
                accounts: [?account],
                onImport: importModel.prepare,
                onOtherAccount: () => model.goTo(OnboardingStep.otherAccount),
              )
            else
              ImportProgress(importModel),
          ],
          actions: [_next(l10n)],
        );
      },
    );
  }
}
