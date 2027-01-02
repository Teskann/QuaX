import 'package:flutter_triple/flutter_triple.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/ui/confirm.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/labeled_pref.dart';
import 'package:quax/ui/list_sheet.dart';

final _log = Logger('NewGroupFilters');

Future<void> showNewGroupFilters(BuildContext context) async {
  final applyToAllGroups = await showListSheet<bool>(context, (_) => const _NewGroupFiltersSheet());
  if (applyToAllGroups == true && context.mounted) {
    await _applyToAllGroups(context);
  }
}

Future<void> _applyToAllGroups(BuildContext context) async {
  final l10n = L10n.of(context);
  try {
    await context.read<GroupsModel>().applyNewGroupFiltersToAllGroups();
    if (context.mounted) showSnackBar(context, icon: '✅', message: l10n.filters_applied_to_all_groups);
  } catch (e, stackTrace) {
    _log.severe('Unable to apply the filters to all groups', e, stackTrace);
    if (context.mounted) showSnackBar(context, icon: '💥', message: l10n.something_broke_in_fritter);
  }
}

/// Closes with true when the user confirmed to apply the filters to all groups.
class _NewGroupFiltersSheet extends StatelessWidget {
  const _NewGroupFiltersSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return ListSheet(
      title: l10n.new_group_filters,
      children: [
        LabeledPref(
          child: PrefSwitch(title: Text(l10n.include_replies), pref: optionNewGroupsIncludeReplies),
        ),
        LabeledPref(
          child: PrefSwitch(title: Text(l10n.include_retweets), pref: optionNewGroupsIncludeRetweets),
        ),
        ScopedBuilder<GroupsModel, List<SubscriptionGroup>>(
          store: context.read<GroupsModel>(),
          onState: (context, groups) => ListTile(
            title: Text(l10n.apply_to_all_groups),
            enabled: groups.isNotEmpty,
            onTap: () => _confirmApplyToAllGroups(context),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmApplyToAllGroups(BuildContext context) async {
    final l10n = L10n.of(context);
    final confirmed = await confirm(
      context,
      title: l10n.apply_to_all_groups,
      content: l10n.apply_to_all_groups_description,
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.apply,
    );
    if (confirmed && context.mounted) Navigator.pop(context, true);
  }
}
