import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/import_data_model.dart';
import 'package:quax/saved/liked_tweet_model.dart';
import 'package:quax/saved/saved_tweet_folder_model.dart';
import 'package:quax/saved/saved_tweet_model.dart';
import 'package:quax/settings/_backup_password_dialogs.dart';
import 'package:quax/settings/_settings_block.dart';
import 'package:quax/settings/backup_part.dart';
import 'package:quax/settings/import_screen.dart';
import 'package:quax/settings/media_quality_migration.dart';
import 'package:quax/subscriptions/subscription_filters.dart';
import 'package:quax/subscriptions/subscription_kind.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:logging/logging.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';

final _log = Logger('importBackup');

// jsonDecode gives back List<dynamic>, which PrefService silently refuses to store
Map<String, dynamic>? _settingsFromJson(Map<String, dynamic>? settings) =>
    settings?.map((key, value) => MapEntry(key, value is List ? List<String>.from(value) : value));

class SettingsData {
  final Map<String, dynamic>? settings;
  final List<Subscription>? subscriptions;
  // A backup older than a kind has no list for it
  final List<SubscriptionKind> subscriptionKinds;
  final List<SubscriptionGroup>? subscriptionGroups;
  final List<SubscriptionGroupMember>? subscriptionGroupMembers;
  final List<SavedTweet>? tweets;
  final List<SavedTweetFolder>? savedTweetFolders;
  final List<LikedTweet>? likedTweets;
  // Only in backups made before the accounts were encrypted
  final List<Account>? plainAccounts;
  final Map<String, dynamic>? encryptedAccounts;

  SettingsData(
      {required this.settings,
      required this.subscriptions,
      this.subscriptionKinds = SubscriptionKind.values,
      required this.subscriptionGroups,
      required this.subscriptionGroupMembers,
      required this.tweets,
      required this.savedTweetFolders,
      required this.likedTweets,
      required this.plainAccounts,
      this.encryptedAccounts});

  factory SettingsData.fromJson(Map<String, dynamic> json) {
    return SettingsData(
        settings: _settingsFromJson(json['settings']),
        subscriptions: _subscriptionsFromJson(json),
        subscriptionKinds: _kindsIn(json),
        subscriptionGroups: json['subscriptionGroups'] != null
            ? List.from(json['subscriptionGroups']).map((e) => SubscriptionGroup.fromMap(e)).toList()
            : null,
        subscriptionGroupMembers: json['subscriptionGroupMembers'] != null
            ? List.from(json['subscriptionGroupMembers']).map((e) => SubscriptionGroupMember.fromMap(e)).toList()
            : null,
        tweets: json['tweets'] != null ? List.from(json['tweets']).map((e) => SavedTweet.fromMap(e)).toList() : null,
        savedTweetFolders: json['savedTweetFolders'] != null
            ? List.from(json['savedTweetFolders']).map((e) => SavedTweetFolder.fromMap(e)).toList()
            : null,
        likedTweets: json['likedTweets'] != null
            ? List.from(json['likedTweets']).map((e) => LikedTweet.fromMap(e)).toList()
            : null,
        plainAccounts:
            json['accounts'] != null ? List.from(json['accounts']).map((e) => Account.fromMap(e)).toList() : null,
        encryptedAccounts: json['encryptedAccounts']);
  }

  Map<String, dynamic> toJson() {
    return {
      'settings': settings,
      for (final kind in SubscriptionKind.values)
        kind.backupKey: _subscriptions(kind)?.map((e) => e.toMap()).toList(),
      'subscriptionGroups': subscriptionGroups?.map((e) => e.toMap()).toList(),
      'subscriptionGroupMembers': subscriptionGroupMembers?.map((e) => e.toMap()).toList(),
      'tweets': tweets?.map((e) => e.toMap()).toList(),
      'savedTweetFolders': savedTweetFolders?.map((e) => e.toMap()).toList(),
      'likedTweets': likedTweets?.map((e) => e.toMap()).toList(),
      'accounts': plainAccounts?.map((e) => e.toMap()).toList(),
      'encryptedAccounts': encryptedAccounts
    };
  }

  /// The members of the groups come with the groups.
  List<BackupPart> get parts => [
        if (settings != null) BackupPart.settings,
        if (subscriptions != null) BackupPart.subscriptions,
        if (subscriptionGroups != null) BackupPart.groups,
        if (tweets != null) BackupPart.savedPosts,
        if (savedTweetFolders != null) BackupPart.savedFolders,
        if (likedTweets != null) BackupPart.likedPosts,
        if (plainAccounts != null || encryptedAccounts != null) BackupPart.accounts,
      ];

  List<Subscription>? _subscriptions(SubscriptionKind kind) {
    final all = subscriptions;
    return all == null ? null : subscriptionsOfKind(all, kind);
  }
}

List<SubscriptionKind> _kindsIn(Map<String, dynamic> json) =>
    SubscriptionKind.values.where((kind) => json[kind.backupKey] != null).toList();

/// Reads the subscriptions of a backup, where each kind has its own list. Null when there is none.
List<Subscription>? _subscriptionsFromJson(Map<String, dynamic> json) {
  final kinds = _kindsIn(json);
  if (kinds.isEmpty) {
    return null;
  }
  return kinds.expand((kind) => List.from(json[kind.backupKey]).map((e) => kind.fromRow(e))).toList();
}

/// Imports the parts of [data] as [modes] says, and merges those it leaves out.
///
/// The page that called it can rebuild or close before it ends, so it reads all it needs from [context] first.
@visibleForTesting
Future<void> restoreBackup(BuildContext context, SettingsData data, ImportModes modes) async {
  var importModel = context.read<ImportDataModel>();
  var groupModel = context.read<GroupsModel>();
  var subscriptionsModel = context.read<SubscriptionsModel>();
  var savedTweetFolderModel = context.read<SavedTweetFolderModel>();
  var savedTweetModel = context.read<SavedTweetModel>();
  var likedTweetModel = context.read<LikedTweetModel>();
  var messenger = ScaffoldMessenger.of(context);
  var l10n = L10n.of(context);
  var prefs = PrefService.of(context);

  if (modes[BackupPart.accounts] != ImportMode.skip) {
    await _restoreAccounts(context, data);
  }

  var settings = data.settings;
  if (settings != null && modes[BackupPart.settings] != ImportMode.skip) {
    // Restored, it would let the home page replace the onboarding before the rest of the backup is written
    await prefs.fromMap({
      // An older backup does not say that it was made before the media quality was split
      if (settings.containsKey(optionImageQuality)) optionMediaQualitySplitMigrated: false,
      ...settings,
    }..remove(optionOnboardingDone));
    await migrateMediaQualityPrefs(prefs);
  }

  final dataToImport = <String, List<ToMappable>>{};
  final replacedTables = <String>{};
  void import(BackupPart part, String table, List<ToMappable>? rows) {
    if (rows == null || modes[part] == ImportMode.skip) return;
    dataToImport[table] = rows;
    if (modes[part] == ImportMode.replace) replacedTables.add(table);
  }

  final subscriptions = data.subscriptions ?? [];
  final members = data.subscriptionGroupMembers;
  for (final kind in data.subscriptionKinds) {
    import(BackupPart.subscriptions, kind.table, subscriptionsOfKind(subscriptions, kind));
  }
  import(BackupPart.groups, tableSubscriptionGroup, data.subscriptionGroups);
  import(BackupPart.groups, tableSubscriptionGroupMember,
      members == null ? null : membersWithKinds(members, subscriptions));
  import(BackupPart.savedPosts, tableSavedTweet, data.tweets);
  import(BackupPart.savedFolders, tableSavedTweetFolder, data.savedTweetFolders);
  import(BackupPart.likedPosts, tableLikedTweet, data.likedTweets);

  await importModel.importData(dataToImport, replacedTables: replacedTables);
  await groupModel.reloadGroups();
  await subscriptionsModel.reloadSubscriptions();
  await savedTweetFolderModel.listFolders();
  await savedTweetModel.listSavedTweets();
  await likedTweetModel.listLikedTweets();

  if (messenger.mounted) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.data_imported_successfully)));
  }
}

Future<void> _restoreAccounts(BuildContext context, SettingsData data) async {
  final encrypted = data.encryptedAccounts;
  final accounts =
      encrypted == null ? data.plainAccounts : await askPasswordAndDecryptAccounts(context, encrypted);
  try {
    for (final account in accounts ?? <Account>[]) {
      await restoreAccount(account);
    }
  } catch (e, stackTrace) {
    // The rest of the backup still restores: the user logs in again
    _log.severe('Could not restore the accounts', e, stackTrace);
  }
}

/// Whether a backup was picked and imported.
Future<bool> importBackup(BuildContext context) async {
  var path = await FlutterFileDialog.pickFile(params: const OpenFileDialogParams());
  if (path == null || !context.mounted) {
    return false;
  }
  final data = SettingsData.fromJson(jsonDecode(File(path).readAsStringSync()));
  if (data.parts.isEmpty) {
    throw const FormatException('Nothing to import in this file');
  }
  final modes = await Navigator.push<ImportModes>(
      context, MaterialPageRoute(builder: (_) => ImportScreen(parts: data.parts)));
  if (modes == null || !context.mounted) {
    return false;
  }
  await restoreBackup(context, data, modes);
  return true;
}

class SettingsDataFragment extends StatelessWidget {
  const SettingsDataFragment({super.key});

  Future<void> _import(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = L10n.of(context).unable_to_import;
    try {
      await importBackup(context);
    } catch (e, stackTrace) {
      _log.severe('Could not import the backup', e, stackTrace);
      if (messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return SettingsBlock(
      children: [
        SettingsRow(
          icon: Icons.file_download_outlined,
          title: l10n.import,
          detail: l10n.import_data_from_another_device,
          onTap: () => _import(context),
        ),
        SettingsRow(
          icon: Icons.file_upload_outlined,
          title: l10n.export,
          detail: l10n.export_your_data,
          onTap: () => Navigator.pushNamed(context, routeSettingsExport),
        ),
      ],
    );
  }
}

/// The backups of older versions do not say whether a group member is an account or a search: a member is a search
/// when the backup has a saved search of its id.
List<SubscriptionGroupMember> membersWithKinds(
    List<SubscriptionGroupMember> members, List<Subscription> subscriptions) {
  final searchIds = subscriptions.whereType<SearchSubscription>().map((s) => s.id).toSet();
  return members
      .map((m) => m.kind.isNotEmpty
          ? m
          : m.withKind((searchIds.contains(m.profile) ? SubscriptionKind.search : SubscriptionKind.user).name))
      .toList();
}
