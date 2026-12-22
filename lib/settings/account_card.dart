import 'package:material_ui/material_ui.dart';
import 'package:quax/client/account_status.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/list_sheet.dart';
import 'package:quax/user.dart';

enum AccountAction { appeal, viewProfile, logIn, remove }

String _nameOf(Account account, L10n l10n) => [account.name, account.screenName]
    .nonNulls
    .firstWhere((name) => name.isNotEmpty, orElse: () => l10n.unknown_username);

class AccountCard extends StatelessWidget {
  final Account account;
  final void Function(AccountAction action) onAction;
  final VoidCallback onShowActions;

  const AccountCard({super.key, required this.account, required this.onAction, required this.onShowActions});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final fix = switch (AccountStatusTracker.of(account.id)) {
      AccountStatus.suspended => (label: l10n.appeal, action: AccountAction.appeal),
      AccountStatus.sessionExpired => (label: l10n.log_in_again, action: AccountAction.logIn),
      null => null,
    };
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onLongPress: onShowActions,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            leading: AccountAvatar(account: account, size: 48),
            title: Text(_nameOf(account, l10n), maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: _AccountDetails(account: account, alignment: CrossAxisAlignment.start),
            trailing: IconButton(
              onPressed: onShowActions,
              icon: const Icon(Icons.more_vert),
              tooltip: l10n.more_options,
            ),
          ),
          if (fix != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton(onPressed: () => onAction(fix.action), child: Text(fix.label)),
            ),
        ]),
      ),
    );
  }
}

class AccountAvatar extends StatelessWidget {
  final Account account;
  final double size;

  const AccountAvatar({super.key, required this.account, required this.size});

  @override
  Widget build(BuildContext context) {
    final pictureUrl = account.pictureUrl;
    if (pictureUrl != null) return UserAvatar(uri: pictureUrl, size: size);
    final name = _nameOf(account, L10n.of(context));
    return CircleAvatar(
      radius: size / 2,
      child: Text(name.characters.first.toUpperCase(), style: TextStyle(fontSize: size * 0.4)),
    );
  }
}

/// The screen name of an account, and why X refuses it when it does.
class _AccountDetails extends StatelessWidget {
  final Account account;
  final CrossAxisAlignment alignment;

  const _AccountDetails({required this.account, required this.alignment});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final status = switch (AccountStatusTracker.of(account.id)) {
      AccountStatus.suspended => (icon: Icons.block, label: l10n.account_suspended_by_x, level: StatusLevel.error),
      AccountStatus.sessionExpired => (icon: Icons.key_off, label: l10n.session_expired, level: StatusLevel.warning),
      null => null,
    };
    return Column(crossAxisAlignment: alignment, children: [
      if (account.screenName case final screenName?)
        Text('@$screenName', maxLines: 1, overflow: TextOverflow.ellipsis),
      if (status != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
            Icon(status.icon, size: 16, color: status.level.iconColor(theme.colorScheme)),
            Flexible(child: Text(status.label, style: theme.textTheme.labelMedium)),
          ]),
        ),
    ]);
  }
}

/// Lets the user pick what to do with [account]. Null when they close the sheet.
Future<AccountAction?> showAccountActions(BuildContext context, Account account) =>
    showListSheet(context, (_) => _AccountActions(account: account));

class _AccountActions extends StatelessWidget {
  final Account account;

  const _AccountActions({required this.account});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AccountAvatar(account: account, size: 72),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            child: Column(children: [
              Text(_nameOf(account, l10n), style: Theme.of(context).textTheme.titleMedium),
              _AccountDetails(account: account, alignment: CrossAxisAlignment.center),
            ]),
          ),
          if (AccountStatusTracker.of(account.id) == AccountStatus.suspended)
            _tile(context, AccountAction.appeal, Icons.gavel, l10n.appeal),
          if (account.screenName != null)
            _tile(context, AccountAction.viewProfile, Icons.person_outline, l10n.view_profile),
          _tile(context, AccountAction.logIn, Icons.login, l10n.log_in_again),
          _tile(context, AccountAction.remove, Icons.delete_outline, l10n.remove_from_quax,
              color: Theme.of(context).colorScheme.error),
        ]),
      ),
    );
  }

  Widget _tile(BuildContext context, AccountAction action, IconData icon, String label, {Color? color}) => ListTile(
        contentPadding: listSheetTilePadding,
        leading: Icon(icon),
        title: Text(label),
        iconColor: color,
        textColor: color,
        onTap: () => Navigator.pop(context, action),
      );
}

/// Asks to confirm the removal of [account] from QuaX. Returns whether it was confirmed.
Future<bool> confirmAccountRemoval(BuildContext context, Account account) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = L10n.of(context);
        final colors = Theme.of(context).colorScheme;
        final screenName = account.screenName;
        final name = screenName == null ? l10n.unknown_username : '@$screenName';
        return AlertDialog(
          icon: Center(child: AccountAvatar(account: account, size: 56)),
          title: Text(l10n.remove_account, style: Theme.of(context).textTheme.titleLarge),
          content: Text(l10n.remove_account_description(name), textAlign: TextAlign.center),
          actions: [
            Row(spacing: 8, children: [
              Expanded(
                child: FilledButton.tonal(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
              ),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: colors.error, foregroundColor: colors.onError),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(l10n.remove_account_button),
                ),
              ),
            ]),
          ],
        );
      },
    ) ??
    false;
