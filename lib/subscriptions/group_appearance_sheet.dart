import 'dart:convert';

// flutter_iconpicker still reads the legacy material theme.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fm;
import 'package:flutter_iconpicker/Models/configuration.dart';
import 'package:flutter_iconpicker/flutter_iconpicker.dart';
import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/subscriptions/group_appearance.dart';
import 'package:quax/subscriptions/group_editor_model.dart';
import 'package:quax/ui/color_dot.dart';

final _quickIcons = [
  defaultGroupIcon,
  ...[
    'memory',
    'newspaper',
    'sports_soccer',
    'photo_camera',
    'palette',
    'science',
    'music_note',
    'sports_esports',
    'public',
    'restaurant',
  ].map((key) => jsonEncode({'pack': 'material', 'key': key})),
];

/// The group's icon on its color. A small pencil badge says it can be changed.
class AppearanceButton extends StatelessWidget {
  final GroupTone tone;
  final String icon;
  final VoidCallback onPressed;

  const AppearanceButton({super.key, required this.tone, required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shape = BorderRadius.circular(18);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Tooltip(
          message: L10n.of(context).color_and_icon,
          child: Material(
            color: tone.background,
            borderRadius: shape,
            child: InkWell(
              borderRadius: shape,
              onTap: onPressed,
              child: SizedBox.square(
                dimension: 56,
                child: Icon(deserializeIconData(icon), size: 28, color: tone.foreground),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: -4,
          bottom: -4,
          child: IgnorePointer(
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHigh,
                shape: BoxShape.circle,
                border: Border.all(color: colors.surface, width: 2),
              ),
              child: Icon(Icons.edit_outlined, size: 14, color: colors.onSurfaceVariant),
            ),
          ),
        ),
      ],
    );
  }
}

void openAppearanceSheet(BuildContext context, GroupEditorModel model) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => ScopedBuilder<GroupEditorModel, GroupEditorState?>(
    store: model,
    onState: (context, state) => state == null ? const SizedBox.shrink() : _AppearanceSheet(model: model, state: state),
  ),
);

class _AppearanceSheet extends StatelessWidget {
  final GroupEditorModel model;
  final GroupEditorState state;

  const _AppearanceSheet({required this.model, required this.state});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.paddingOf(context).bottom + 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label(l10n.color),
          _ColorChoices(selected: state.draft.color, onPicked: model.pickColor),
          const SizedBox(height: 16),
          _Label(l10n.icon),
          _IconChoices(
            selected: state.draft.icon,
            tone: groupTone(context, state.draft.color),
            onPicked: model.pickIcon,
          ),
        ],
      ),
    );
  }
}

const _colorColumns = 6;
const _iconColumns = 6;
const _iconTileSize = 48.0;
const _iconTileRadius = 14.0;

Widget _choiceGrid(int columns, List<Widget> children) => GridView.count(
  crossAxisCount: columns,
  shrinkWrap: true,
  physics: const NeverScrollableScrollPhysics(),
  padding: EdgeInsets.zero,
  mainAxisSpacing: 4,
  children: children.map((child) => Center(child: child)).toList(),
);

class _Label extends StatelessWidget {
  final String text;

  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    );
  }
}

class _ColorChoices extends StatelessWidget {
  final Color? selected;
  final ValueChanged<Color?> onPicked;

  const _ColorChoices({required this.selected, required this.onPicked});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final selected = this.selected;
    final shown = selected == null ? null : nearestGroupColor(selected);
    return _choiceGrid(_colorColumns, [
      for (final (index, color) in [null, ...groupColors].indexed)
        ColorDot(
          color: groupTone(context, color).background,
          checkColor: groupTone(context, color).foreground,
          size: 44,
          label: color == null ? l10n.default_color : l10n.color_number(index),
          selected: color == shown,
          onTap: () => onPicked(color),
        ),
    ]);
  }
}

class _IconChoices extends StatelessWidget {
  final String selected;
  final GroupTone tone;
  final ValueChanged<String> onPicked;

  const _IconChoices({required this.selected, required this.tone, required this.onPicked});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final icons = _quickIcons.contains(selected)
        ? _quickIcons
        : [selected, ..._quickIcons.take(_quickIcons.length - 1)];
    return _choiceGrid(_iconColumns, [
      ...icons.indexed.map((entry) {
        final (index, icon) = entry;
        final isSelected = icon == selected;
        return IconButton(
          isSelected: isSelected,
          style: IconButton.styleFrom(
            backgroundColor: isSelected ? tone.background : colors.surfaceContainerHigh,
            foregroundColor: isSelected ? tone.foreground : colors.onSurfaceVariant,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(_iconTileRadius)),
            fixedSize: const Size.square(_iconTileSize),
          ),
          icon: Icon(deserializeIconData(icon), semanticLabel: L10n.of(context).icon_number(index + 1)),
          onPressed: () => onPicked(icon),
        );
      }),
      _PickAnotherIcon(selected: selected, tone: tone, onPicked: onPicked),
    ]);
  }
}

/// Opens the picker of every Material icon.
class _PickAnotherIcon extends StatelessWidget {
  final String selected;
  final GroupTone tone;
  final ValueChanged<String> onPicked;

  const _PickAnotherIcon({required this.selected, required this.tone, required this.onPicked});

  Future<void> _pick(BuildContext context) async {
    final l10n = L10n.of(context);
    final theme = Theme.of(context);
    final icon = await showIconPicker(
      context,
      configuration: SinglePickerConfiguration(
        iconPackModes: [IconPack.material],
        preSelected: _decodePickerIcon(selected),
        title: Text(l10n.icon, style: theme.textTheme.headlineSmall),
        closeChild: Text(l10n.close, style: TextStyle(color: theme.colorScheme.onSurface)),
        searchHintText: l10n.search,
        noResultsText: l10n.no_results_for,
        iconPickerShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        backgroundColor: theme.colorScheme.surfaceContainerHigh,
        iconSize: 38,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        iconBuilder: (context, icon, isSelected, onTap) => _PickerIcon(
          icon: icon,
          selected: isSelected,
          tone: tone,
          onTap: () => onTap(icon, onSelected: () => Navigator.pop(context, icon)),
        ),
      ),
    );
    if (icon != null) {
      onPicked(jsonEncode(serializeIcon(icon)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // The icon picker uses Flutter's own material library, so it needs its own theme
    return fm.Theme(
      data: _pickerTheme(Theme.of(context)),
      child: Builder(
        builder: (themed) => IconButton(
          tooltip: L10n.of(context).pick_an_icon,
          style: IconButton.styleFrom(
            foregroundColor: colors.primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_iconTileRadius),
              side: BorderSide(color: colors.outlineVariant),
            ),
            fixedSize: const Size.square(_iconTileSize),
          ),
          icon: const Icon(Icons.more_horiz),
          onPressed: () => _pick(themed),
        ),
      ),
    );
  }
}

IconPickerIcon? _decodePickerIcon(String serialized) {
  try {
    return deserializeIcon(Map<String, dynamic>.from(jsonDecode(serialized) as Map));
  } catch (_) {
    return null;
  }
}

class _PickerIcon extends StatelessWidget {
  final IconPickerIcon icon;
  final bool selected;
  final GroupTone tone;
  final VoidCallback onTap;

  const _PickerIcon({required this.icon, required this.selected, required this.tone, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? tone.background : Colors.transparent,
      borderRadius: BorderRadius.circular(_iconTileRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Icon(
          icon.data,
          size: 26,
          semanticLabel: icon.name.replaceAll('_', ' '),
          color: selected ? tone.foreground : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

fm.ThemeData _pickerTheme(ThemeData theme) {
  final colors = theme.colorScheme;
  return fm.ThemeData(
    colorScheme: fm.ColorScheme.fromSeed(seedColor: colors.primary, brightness: theme.brightness),
    inputDecorationTheme: fm.InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerHighest,
      border: fm.OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
    ),
  );
}
