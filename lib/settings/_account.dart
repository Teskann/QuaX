import 'dart:async';

import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/client/appeal_webview.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/settings/account_row.dart';
import 'package:quax/settings/accounts_model.dart';
import 'package:quax/ui/action_row.dart';
import 'package:quax/ui/errors.dart';

Future<void> openAccountSettings(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsAccountFragment()));

class SettingsAccountFragment extends StatefulWidget {
  final AccountsModel? model;
  final Future<void> Function(BuildContext context) logIn;

  const SettingsAccountFragment({super.key, this.model, this.logIn = openAddAccount});

  @override
  State<SettingsAccountFragment> createState() => _SettingsAccountFragment();
}

class _SettingsAccountFragment extends State<SettingsAccountFragment> {
  late final _model = widget.model ?? AccountsModel();

  @override
  void initState() {
    super.initState();
    unawaited(_model.load().then((_) => _model.fetchMissingProfiles()));
  }

  @override
  void dispose() {
    _model.destroy();
    super.dispose();
  }

  /// Opens a page, then reloads the accounts, which it may have changed.
  Future<void> _openThenReload(Future<void> Function() page) async {
    await page();
    if (mounted) await _model.load();
  }

  Future<void> _run(AccountAction action, Account account) => switch (action) {
        AccountAction.appeal => _openThenReload(() => openAppeal(context, account)),
        AccountAction.logIn => _openThenReload(() => widget.logIn(context)),
        AccountAction.viewProfile => _openThenReload(() => Navigator.pushNamed(context, routeProfile,
            arguments: ProfileScreenArguments.fromScreenName(account.screenName!, null))),
        AccountAction.remove => _remove(account),
      };

  Future<void> _remove(Account account) async {
    if (await confirmAccountRemoval(context, account) && mounted) await _model.remove(account);
  }

  Future<void> _showActions(Account account) async {
    final action = await showAccountActions(context, account);
    if (action != null && mounted) await _run(action, account);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.account)),
      body: TripleBuilder<AccountsModel, List<Account>>(
        store: _model,
        builder: (context, triple) {
          if (triple.state.isNotEmpty) return _rows(triple.state);
          if (triple.isLoading) return const LinearProgressIndicator();
          if (triple.error != null) {
            return ListView(
              padding: _padding,
              children: [
                ErrorCard(
                  error: triple.error,
                  stackTrace: null,
                  prefix: (l10n) => l10n.catastrophic_failure,
                  onRetry: _model.load,
                ),
                _addRow(l10n),
              ],
            );
          }
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [Text(l10n.no_account_available_message), _addRow(l10n)],
            ),
          );
        },
      ),
    );
  }

  EdgeInsets get _padding => EdgeInsets.fromLTRB(16, 4, 16, 16 + MediaQuery.paddingOf(context).bottom);

  Widget _rows(List<Account> accounts) => ListView(
    padding: _padding,
    children: [
      for (final account in accounts)
        AccountRow(
          key: ValueKey(account.id),
          account: account,
          onAction: (action) => _run(action, account),
          onShowActions: () => _showActions(account),
        ),
      _addRow(L10n.of(context)),
    ],
  );

  Widget _addRow(L10n l10n) => IconActionRow(
    icon: Icons.add,
    title: l10n.add_account,
    subtitle: l10n.add_account_warning,
    onTap: () => _openThenReload(() => widget.logIn(context)),
  );
}
