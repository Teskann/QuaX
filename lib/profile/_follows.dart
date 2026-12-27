import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/users_screen.dart';
import 'package:quax/user.dart';

/// The accounts [user] follows, or those that follow them.
UsersScreen profileFollowsScreen(BuildContext context, UserWithExtra user, {required bool following}) {
  final l10n = L10n.of(context);
  final seenIds = <String>{};
  return UsersScreen(
    title: following ? l10n.following : l10n.followers,
    fetch: (cursor) async {
      final type = following ? 'following' : 'followers';
      final result = await Twitter.getProfileFollows(user.idStr!, type, cursor: cursor, count: 20);
      final next = result.cursorBottom;
      final fresh = result.users.where((u) => u.idStr != null && seenIds.add(u.idStr!)).toList();
      final end = next == null || next.isEmpty || next == '0' || next == cursor || fresh.isEmpty;
      return (items: fresh, nextCursor: end ? null : next);
    },
    errorPrefix: (l10n) => l10n.unable_to_load_the_list_of_follows,
    newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_follows,
    emptyMessage: following
        ? l10n.this_user_does_not_follow_anyone
        : l10n.this_user_does_not_have_anyone_following_them,
  );
}
