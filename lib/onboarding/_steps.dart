import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/onboarding/_entrance.dart';
import 'package:quax/onboarding/_main_account_warning.dart';
import 'package:quax/onboarding/_on_device_animation.dart';
import 'package:quax/onboarding/_page.dart';
import 'package:quax/onboarding/onboarding_model.dart';
import 'package:quax/onboarding/_theme_picker.dart';
import 'package:quax/ui/action_row.dart';
import 'package:quax/ui/errors.dart';

class WelcomeStep extends StatelessWidget {
  final OnboardingModel model;
  final Future<bool> Function() importBackup;

  const WelcomeStep({super.key, required this.model, required this.importBackup});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final skip = model.state.welcomePlayed;
    return OnboardingPage(
      model: model,
      busy: model.isLoading,
      illustration: OnDeviceAnimation(skip: skip, onPlayed: model.playedWelcome),
      title: l10n.onboarding_welcome_title,
      // One after the other once the drawing is over, in the order they are read
      text: Entrance(delay: OnDeviceAnimation.duration, skip: skip, child: Text(l10n.onboarding_welcome_text)),
      content: [
        if (model.error != null)
          ErrorCard(error: model.error, stackTrace: null, prefix: (l10n) => l10n.unable_to_import),
      ],
      actions: [
        Entrance(
          delay: OnDeviceAnimation.duration + const Duration(milliseconds: 600),
          skip: skip,
          child: FilledButton(
            onPressed: model.isLoading ? null : () => model.goTo(OnboardingStep.theme),
            child: Text(l10n.onboarding_start_fresh),
          ),
        ),
        Entrance(
          delay: OnDeviceAnimation.duration + const Duration(milliseconds: 800),
          skip: skip,
          child: FilledButton.tonal(
            onPressed: model.isLoading ? null : () => model.importBackup(importBackup),
            child: Text(l10n.import_backup),
          ),
        ),
      ],
    );
  }
}

class ThemeStep extends StatelessWidget {
  final OnboardingModel model;

  const ThemeStep({super.key, required this.model});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return OnboardingPage(
      model: model,
      title: l10n.onboarding_theme_title,
      text: Text(l10n.onboarding_theme_text),
      content: [
        const ThemePicker(),
      ],
      actions: [FilledButton(onPressed: () => model.goTo(OnboardingStep.login), child: Text(l10n.next))],
    );
  }
}

class LoginStep extends StatelessWidget {
  final OnboardingModel model;
  final Future<Account?> Function() logIn;
  final Future<void> Function(Account account) logOut;

  const LoginStep({super.key, required this.model, required this.logIn, required this.logOut});

  @override
  Widget build(BuildContext context) {
    final account = model.state.account;
    // Logging in again would only add sign-ins, which X may take for a bot and lock the account
    return account == null ? _loggedOut(context) : _loggedIn(context, account);
  }

  Widget _loggedOut(BuildContext context) {
    final l10n = L10n.of(context);
    return OnboardingPage(
      model: model,
      busy: model.isLoading,
      title: l10n.onboarding_login_title,
      text: Text(l10n.onboarding_login_text),
      content: [
        if (model.error != null) ErrorCard(error: model.error, stackTrace: null, prefix: (l10n) => l10n.login),
        const MainAccountWarning(),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            shape: const Border(),
            tilePadding: const EdgeInsets.symmetric(horizontal: 14),
            leading: const Icon(Icons.help_outline),
            title: Text(l10n.onboarding_account_usage_title, style: rowTitleStyle),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            children: [Text(l10n.onboarding_account_usage_text)],
          ),
        ),
      ],
      actions: [
        FilledButton(onPressed: model.isLoading ? null : () => model.logIn(logIn), child: Text(l10n.login)),
        FilledButton.tonal(
            onPressed: model.isLoading ? null : () => model.goTo(OnboardingStep.noAccount),
            child: Text(l10n.onboarding_not_now)),
      ],
    );
  }

  Widget _loggedIn(BuildContext context, Account account) {
    final l10n = L10n.of(context);
    return OnboardingPage(
      model: model,
      busy: model.isLoading,
      title: l10n.onboarding_logged_in_title,
      text: switch (account.screenName) {
        final screenName? => Text(l10n.onboarding_logged_in_text(screenName)),
        null => null,
      },
      content: [
        if (model.error != null) ErrorCard(error: model.error, stackTrace: null, prefix: (l10n) => l10n.log_out),
      ],
      actions: [
        FilledButton(
            onPressed: model.isLoading ? null : () => model.goTo(OnboardingStep.subscriptions),
            child: Text(l10n.next)),
        FilledButton.tonal(
            onPressed: model.isLoading ? null : () => model.logOut(logOut), child: Text(l10n.log_out)),
      ],
    );
  }
}

class NoAccountStep extends StatelessWidget {
  final OnboardingModel model;
  final Future<Account?> Function() logIn;

  const NoAccountStep({super.key, required this.model, required this.logIn});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return OnboardingPage(
      model: model,
      busy: model.isLoading,
      title: l10n.onboarding_no_account_title,
      text: Text(l10n.onboarding_no_account_text),
      content: [
        if (model.error != null) ErrorCard(error: model.error, stackTrace: null, prefix: (l10n) => l10n.login),
      ],
      actions: [
        FilledButton(onPressed: model.isLoading ? null : () => model.logIn(logIn), child: Text(l10n.login)),
        FilledButton.tonal(
            onPressed: model.isLoading ? null : () => model.goTo(OnboardingStep.updates),
            child: Text(l10n.onboarding_continue_without_account)),
      ],
    );
  }
}

class UpdatesStep extends StatelessWidget {
  final OnboardingModel model;

  const UpdatesStep({super.key, required this.model});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return OnboardingPage(
      model: model,
      title: l10n.onboarding_updates_title,
      text: Text(l10n.onboarding_updates_text),
      content: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: model.state.shouldCheckForUpdates,
          onChanged: model.setShouldCheckForUpdates,
          title: Text(l10n.onboarding_updates_at_launch, style: rowTitleStyle),
          subtitle: Text(
            l10n.onboarding_updates_at_launch_description,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ],
      actions: [FilledButton(onPressed: () => model.goTo(OnboardingStep.community), child: Text(l10n.next))],
    );
  }
}

class CommunityStep extends StatelessWidget {
  final OnboardingModel model;
  final Future<void> Function() joinDiscord;
  final VoidCallback onFinish;

  const CommunityStep({super.key, required this.model, required this.joinDiscord, required this.onFinish});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return OnboardingPage(
      model: model,
      title: l10n.onboarding_all_set_title,
      text: Text(l10n.discord_popup_message),
      content: [
        IconActionRow(
          icon: Icons.forum,
          title: l10n.join_our_discord,
          onTap: joinDiscord,
        ),
      ],
      actions: [FilledButton(onPressed: onFinish, child: Text(l10n.finish))],
    );
  }
}
