import 'package:material_ui/material_ui.dart';
import 'package:quax/client/account_status.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/action_row.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/list_sheet.dart';
import 'package:quax/user.dart';

enum AccountAction { appeal, viewProfile, logIn, remove }

String accountName(Account account, L10n l10n) => [
  account.name,
  account.screenName,
].nonNulls.firstWhere((name) => name.isNotEmpty, orElse: () => l10n.unknown_username);

class AccountRow extends StatelessWidget {
  final Account account;
  final void Function(AccountAction action) onAction;
  final VoidCallback onShowActions;

  const AccountRow({super.key, required this.account, required this.onAction, required this.onShowActions});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final fix = switch (AccountStatusTracker.of(account.id)) {
      AccountStatus.suspended => (label: l10n.appeal, action: AccountAction.appeal),
      AccountStatus.sessionExpired => (label: l10n.log_in_again, action: AccountAction.logIn),
      null => null,
    };
    return InkWell(
      onTap: onShowActions,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            AccountAvatar(account: account, size: ActionRow.leadingSize),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(accountName(account, l10n), maxLines: 1, overflow: TextOverflow.ellipsis, style: rowTitleStyle),
                  _ScreenName(account),
                  _Status(account),
                ],
              ),
            ),
            if (fix != null) ...[
              const SizedBox(width: 8),
              // A long label takes several lines rather than the place of the name
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.widthOf(context) * 0.4),
                child: FilledButton(
                  onPressed: () => onAction(fix.action),
                  child: Text(fix.label, textAlign: TextAlign.center),
                ),
              ),
            ],
          ],
        ),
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
    final name = accountName(account, L10n.of(context));
    return CircleAvatar(
      radius: size / 2,
      child: Text(name.characters.first.toUpperCase(), style: TextStyle(fontSize: size * 0.4)),
    );
  }
}

class _ScreenName extends StatelessWidget {
  final Account account;

  const _ScreenName(this.account);

  @override
  Widget build(BuildContext context) {
    final screenName = account.screenName;
    if (screenName == null) return const SizedBox.shrink();
    return Text(
      '@$screenName',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }
}

/// Why X refuses an account, when it does.
class _Status extends StatelessWidget {
  final Account account;

  const _Status(this.account);

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final status = switch (AccountStatusTracker.of(account.id)) {
      AccountStatus.suspended => (label: l10n.account_suspended_by_x, level: StatusLevel.error),
      AccountStatus.sessionExpired => (label: l10n.session_expired, level: StatusLevel.warning),
      null => null,
    };
    if (status == null) return const SizedBox.shrink();
    return Text(
      status.label,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: status.level.iconColor(Theme.of(context).colorScheme),
      ),
    );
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
    return ListSheet(
      children: [
        AccountAvatar(account: account, size: 72),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: Column(
            children: [
              Text(accountName(account, l10n), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              _ScreenName(account),
              const SizedBox(height: 4),
              _Status(account),
            ],
          ),
        ),
        if (AccountStatusTracker.of(account.id) == AccountStatus.suspended)
          _tile(context, AccountAction.appeal, Icons.gavel, l10n.appeal),
        if (account.screenName != null)
          _tile(context, AccountAction.viewProfile, Icons.person_outline, l10n.view_profile),
        _tile(context, AccountAction.logIn, Icons.login, l10n.log_in_again),
        _tile(
          context,
          AccountAction.remove,
          Icons.delete_outline,
          l10n.remove_from_quax,
          color: Theme.of(context).colorScheme.error,
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _tile(BuildContext context, AccountAction action, IconData icon, String label, {Color? color}) => ListTile(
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
          title: Text(l10n.remove_account),
          content: Text(l10n.remove_account_description(name), textAlign: TextAlign.center),
          actions: [
            Row(
              spacing: 8,
              children: [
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
              ],
            ),
          ],
        );
      },
    ) ??
    false;
