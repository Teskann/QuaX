import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/ui/list_sheet.dart';
import 'package:quax/ui/action_row.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/settings/_backup_password_dialogs.dart';
import 'package:quax/settings/_data.dart';
import 'package:quax/settings/backup_part.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:intl/intl.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/stacked_buttons.dart';

class SettingsExportScreen extends StatefulWidget {
  const SettingsExportScreen({super.key});

  @override
  State<SettingsExportScreen> createState() => _SettingsExportScreenState();
}

class _SettingsExportScreenState extends State<SettingsExportScreen> {
  Set<BackupPart> _picked = const {};

  /// The members of the groups mean nothing without the groups and the subscriptions they link.
  bool get _canPickMembers => _picked.containsAll(const {BackupPart.subscriptions, BackupPart.groups});

  void _toggle(BackupPart part) => setState(() {
    _picked = _picked.contains(part) ? _picked.difference({part}) : {..._picked, part};
    if (!_canPickMembers) _picked = _picked.difference({BackupPart.groupMembers});
  });

  T? _ifPicked<T>(BackupPart part, T value) => _picked.contains(part) ? value : null;

  Future<void> _export() async {
    final groups = context.read<GroupsModel>();
    final folders = context.read<SavedTweetFolderModel>();
    final likedPosts = context.read<LikedTweetModel>();
    final subscriptions = context.read<SubscriptionsModel>();
    final savedPosts = context.read<SavedTweetModel>();
    final prefs = PrefService.of(context, listen: false);

    final accounts = _picked.contains(BackupPart.accounts) ? await encryptAccountsToExport(context) : (encrypted: null);
    if (accounts == null) return;

    await groups.reloadGroups();
    await subscriptions.reloadSubscriptions();
    await savedPosts.listSavedTweets();
    await folders.listFolders();
    await likedPosts.listLikedTweets();

    // The stores keep their errors, and the backup would silently miss what could not be read
    final stores = <Store<Object>>[groups, subscriptions, savedPosts, folders, likedPosts];
    if (stores.any((store) => store.triple.error != null)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(L10n.of(context).something_broke_in_fritter)),
        );
      }
      return;
    }

    await _save(
      SettingsData(
        settings: _ifPicked(BackupPart.settings, prefs.toMap()),
        subscriptions: _ifPicked(BackupPart.subscriptions, subscriptions.state),
        subscriptionGroups: _ifPicked(BackupPart.groups, groups.state),
        subscriptionGroupMembers: _picked.contains(BackupPart.groupMembers) ? await groups.listGroupMembers() : null,
        tweets: _ifPicked(BackupPart.savedPosts, savedPosts.state),
        savedTweetFolders: _ifPicked(BackupPart.savedFolders, folders.state),
        likedTweets: _ifPicked(BackupPart.likedPosts, likedPosts.state),
        plainAccounts: null,
        encryptedAccounts: accounts.encrypted,
      ),
    );
  }

  Future<void> _save(SettingsData data) async {
    final fileName = 'quax-${DateFormat('yyyy-MM-dd', 'en_US').format(DateTime.now())}.json';
    final path = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(fileName: fileName, data: utf8.encode(jsonEncode(data.toJson()))),
    );
    if (path == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(L10n.of(context).data_exported_to_fileName(fileName))),
    );
  }

  Widget _row(L10n l10n, BackupPart part) => CheckboxListTile(
    contentPadding: checkboxRowPadding,
    title: Text(part.title(l10n), style: rowTitleStyle),
    subtitle: part == BackupPart.accounts ? Text(l10n.export_accounts_details) : null,
    value: _picked.contains(part),
    onChanged: part == BackupPart.groupMembers && !_canPickMembers ? null : (_) => _toggle(part),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.export)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: ListView(children: [for (final part in BackupPart.values) _row(l10n, part)])),
            Padding(
              padding: const EdgeInsets.all(16),
              child: StackedButtons(
                children: [FilledButton(onPressed: _picked.isEmpty ? null : _export, child: Text(l10n.export))],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
