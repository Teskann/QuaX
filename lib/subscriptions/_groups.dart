import 'dart:math';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/group_screen.dart';
import 'package:quax/subscriptions/group_appearance.dart';
import 'package:quax/subscriptions/group_editor.dart';

class GroupsHeader extends StatelessWidget {
  final bool collapsed;
  final VoidCallback onToggleCollapsed;

  const GroupsHeader({super.key, required this.collapsed, required this.onToggleCollapsed});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
      child: Row(
        children: [
          Expanded(child: SectionTitle(l10n.groups)),
          IconButton(
            onPressed: onToggleCollapsed,
            tooltip: collapsed ? l10n.show_groups : l10n.hide_groups,
            icon: AnimatedRotation(
              turns: collapsed ? 0.5 : 0,
              duration: const Duration(milliseconds: 200),
              child: const Icon(Icons.expand_less),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;

  const SectionTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(title, style: theme.textTheme.titleMedium?.merge(titleStyle));
  }
}

const _nameSize = 14.0;
const _nameHeight = 1.2;

class GroupsGrid extends StatelessWidget {
  final List<SubscriptionGroup> groups;

  const GroupsGrid({super.key, required this.groups});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        // Two lines of a name, however big the text is
        mainAxisExtent: max(60, MediaQuery.textScalerOf(context).scale(_nameSize) * _nameHeight * 2),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: groups.length + 1,
      itemBuilder: (context, index) => index < groups.length ? GroupTile(group: groups[index]) : const _NewGroupTile(),
    );
  }
}

/// Opens the feed of the group, or its editor on a long press.
class GroupTile extends StatelessWidget {
  final SubscriptionGroup group;

  const GroupTile({super.key, required this.group});

  @override
  Widget build(BuildContext context) {
    final tone = groupTone(context, group.color);
    void edit() => openGroupEditor(context, id: group.id);
    return Semantics(
      customSemanticsActions: {CustomSemanticsAction(label: L10n.of(context).edit_group): edit},
      child: _GroupGridTile(
        icon: group.iconData,
        label: group.name,
        background: tone.background,
        foreground: tone.foreground,
        onTap: () => Navigator.pushNamed(
          context,
          routeGroup,
          arguments: GroupScreenArguments(id: group.id, name: group.name),
        ),
        onLongPress: edit,
      ),
    );
  }
}

class _NewGroupTile extends StatelessWidget {
  const _NewGroupTile();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _GroupGridTile(
      icon: Icons.add,
      label: L10n.of(context).new_group,
      background: colors.surfaceContainerHigh,
      foreground: colors.onSurface,
      onTap: () => openGroupEditor(context),
    );
  }
}

class _GroupGridTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _GroupGridTile({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 60,
              color: background,
              child: Icon(icon, size: 24, color: foreground),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: _nameSize, fontWeight: FontWeight.w700, height: _nameHeight),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
