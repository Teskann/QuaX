import 'package:quax/generated/l10n.dart';

/// The parts of a backup the user can pick.
enum BackupPart {
  settings,
  subscriptions,
  groups,
  groupMembers,
  savedPosts,
  savedFolders,
  likedPosts,
  accounts;

  String title(L10n l10n) => switch (this) {
    settings => l10n.settings,
    subscriptions => l10n.subscriptions,
    groups => l10n.groups,
    groupMembers => l10n.export_subscription_group_members,
    savedPosts => l10n.export_tweets,
    savedFolders => l10n.export_saved_folders,
    likedPosts => l10n.export_liked_posts,
    accounts => l10n.export_accounts,
  };
}
