import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/settings/account_row.dart';
import 'package:quax/ui/action_row.dart';

/// The accounts to import the subscriptions of: those logged in, then any other.
class ImportChoices extends StatelessWidget {
  final List<Account> accounts;
  final ValueChanged<String> onImport;
  final VoidCallback onOtherAccount;

  const ImportChoices({super.key, required this.accounts, required this.onImport, required this.onOtherAccount});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Column(
      children: [
        for (final account in accounts)
          // The username is unknown for some accounts saved by older versions
          if (account.screenName case final screenName?)
            ActionRow(
              leading: AccountAvatar(account: account, size: ActionRow.leadingSize),
              title: accountName(account, l10n),
              subtitle: '@$screenName',
              trailing: FilledButton(onPressed: () => onImport(screenName), child: Text(l10n.import)),
            ),
        IconActionRow(icon: Icons.search, title: l10n.onboarding_import_from_another_account, onTap: onOtherAccount),
      ],
    );
  }
}
