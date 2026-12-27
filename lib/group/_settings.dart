import 'package:material_ui/material_ui.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/ui/list_sheet.dart';

void showFeedSettings(BuildContext context, GroupModel model) {
  showListSheet<void>(context, (context) {
    return ListSheet(
      title: L10n.of(context).filters,
      children: [
        Container(
          alignment: Alignment.centerLeft,
          margin: const EdgeInsets.only(bottom: 8, left: 24, right: 24),
          child: Text(
            L10n.of(context).note_due_to_a_twitter_limitation_not_all_tweets_may_be_included,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
        ScopedBuilder<GroupModel, SubscriptionGroupGet>(
          store: model,
          onState: (_, state) {
            return Column(
              children: [
                SwitchListTile(
                  title: Text(L10n.of(context).include_replies),
                  value: model.state.includeReplies,
                  onChanged: (value) async {
                    await model.toggleSubscriptionGroupIncludeReplies(value);
                  },
                ),
                SwitchListTile(
                  title: Text(L10n.of(context).include_retweets),
                  value: model.state.includeRetweets,
                  onChanged: (value) async {
                    await model.toggleSubscriptionGroupIncludeRetweets(value);
                  },
                ),
                if (state.isMainFeed)
                  SwitchListTile(
                    title: Text(L10n.of(context).include_accounts_in_groups),
                    value: state.includeGroupMembers,
                    onChanged: (value) async {
                      await model.toggleMainFeedIncludeGroupMembers(value);
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  });
}
