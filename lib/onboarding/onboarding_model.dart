import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/database/entities.dart';

enum OnboardingStep { welcome, theme, login, noAccount, subscriptions, otherAccount, updates, community }

class OnboardingState {
  /// Steps the user went through, the current one last, so that going back retraces their path.
  final List<OnboardingStep> path;

  /// The account QuaX uses, logged in during the onboarding or saved before it.
  final Account? account;

  /// Whether the user got to this step by going back.
  final bool wentBack;

  /// Whether the welcome drawing played once already, so that it shows at once when it is built again, such as after
  /// going back or turning the screen.
  final bool welcomePlayed;

  /// What the user picked on the update step, off until they turn it on.
  final bool shouldCheckForUpdates;

  const OnboardingState(
      {required this.path,
      this.account,
      this.wentBack = false,
      this.welcomePlayed = false,
      this.shouldCheckForUpdates = false});

  OnboardingStep get step => path.last;

  /// Whether the user saw the update step. A restored backup skips it and keeps its own choice.
  bool get choseUpdateCheck => path.contains(OnboardingStep.updates);

  bool get canGoBack => path.length > 1;

  OnboardingState _copy(
          {List<OnboardingStep>? path, Account? account, bool? wentBack, bool? welcomePlayed, bool? shouldCheckForUpdates}) =>
      OnboardingState(
          path: path ?? this.path,
          account: account ?? this.account,
          wentBack: wentBack ?? this.wentBack,
          welcomePlayed: welcomePlayed ?? this.welcomePlayed,
          shouldCheckForUpdates: shouldCheckForUpdates ?? this.shouldCheckForUpdates);

  OnboardingState goTo(OnboardingStep step, {Account? account}) =>
      _copy(path: [...path, step], account: account, wentBack: false);

  OnboardingState back() => canGoBack ? _copy(path: path.sublist(0, path.length - 1), wentBack: true) : this;

  OnboardingState playedWelcome() => _copy(welcomePlayed: true);

  OnboardingState withAccount(Account account) => _copy(account: account);

  OnboardingState withShouldCheckForUpdates(bool shouldCheckForUpdates) => _copy(shouldCheckForUpdates: shouldCheckForUpdates);

  OnboardingState loggedOut() => OnboardingState(
      path: path, wentBack: wentBack, welcomePlayed: welcomePlayed, shouldCheckForUpdates: shouldCheckForUpdates);
}

class OnboardingModel extends Store<OnboardingState> {
  OnboardingModel() : super(const OnboardingState(path: [OnboardingStep.welcome]));

  void goTo(OnboardingStep step) => update(state.goTo(step));

  void back() => update(state.back());

  void playedWelcome() => update(state.playedWelcome());

  void setShouldCheckForUpdates(bool shouldCheckForUpdates) => update(state.withShouldCheckForUpdates(shouldCheckForUpdates));

  /// Takes the first of the [accounts] already saved, such as one logged in before the app was closed, so that the
  /// user is not asked to log in again.
  void restoreAccount(List<Account> accounts) {
    if (accounts.isNotEmpty && state.account == null) {
      update(state.withAccount(accounts.first));
    }
  }

  /// Restores a backup with [pick], which tells whether one was picked. A restored backup holds the settings,
  /// accounts and subscriptions, so only the community step is left.
  Future<void> importBackup(Future<bool> Function() pick) => execute(() async {
        final imported = await pick();
        return imported ? state.goTo(OnboardingStep.community) : state;
      });

  /// Logs in with [logIn], which gives the account, or null when the user gave up.
  Future<void> logIn(Future<Account?> Function() logIn) => execute(() async {
        final account = await logIn();
        return account == null ? state : state.goTo(OnboardingStep.subscriptions, account: account);
      });

  /// Removes the account from QuaX, so that the user can log in with another one.
  Future<void> logOut(Future<void> Function(Account account) logOut) => execute(() async {
        final account = state.account;
        if (account != null) {
          await logOut(account);
        }
        return state.loggedOut();
      });
}
