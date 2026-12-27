import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';

typedef GroupTone = ({Color background, Color foreground});

/// The colors a group can have, as saved, with the shade each one is shown in. They are all as light and as vivid as
/// each other, so that no group stands out more than another, and dark enough for white text.
final Map<Color, Color> _groupShades = {
  Colors.red: Color(0xFFAF4F52),
  Colors.orange: Color(0xFFAA5823),
  Colors.amber: Color(0xFF926A01),
  Colors.green: Color(0xFF28864B),
  Colors.teal: Color(0xFF00837E),
  Colors.lightBlue: Color(0xFF077BAB),
  Colors.indigo: Color(0xFF526DBA),
  Colors.deepPurple: Color(0xFF7860B2),
  Colors.purple: Color(0xFF955599),
  Colors.pink: Color(0xFFA84F75),
  Colors.blueGrey: Color(0xFF69737D),
};

final List<Color> groupColors = _groupShades.keys.toList();

/// The one of [groupColors] nearest to [color], as a group may have been saved with any other color.
Color nearestGroupColor(Color color) {
  final hsl = HSLColor.fromColor(color);
  if (hsl.saturation < 0.25) return Colors.blueGrey;
  double distance(Color other) {
    final gap = (HSLColor.fromColor(other).hue - hsl.hue).abs();
    return min(gap, 360 - gap);
  }

  return groupColors.where((other) => other != Colors.blueGrey).reduce((a, b) => distance(b) < distance(a) ? b : a);
}

GroupTone groupTone(BuildContext context, Color? color) {
  final colors = Theme.of(context).colorScheme;
  return color == null
      ? (background: colors.surfaceContainerHigh, foreground: colors.onSurface)
      : (background: _groupShades[nearestGroupColor(color)]!, foreground: Colors.white);
}

const _maxShownGroupTags = 2;

class GroupTags extends StatelessWidget {
  final List<SubscriptionGroup> groups;

  const GroupTags({super.key, required this.groups});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        ...groups.take(_maxShownGroupTags).map((group) {
          final tone = groupTone(context, group.color);
          return _Tag(
            icon: group.iconData,
            label: group.name,
            background: tone.background,
            foreground: tone.foreground,
          );
        }),
        if (groups.length > _maxShownGroupTags)
          _Tag(
            label: '+${groups.length - _maxShownGroupTags}',
            background: colors.surfaceContainerHighest,
            foreground: colors.onSurfaceVariant,
          ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color background;
  final Color foreground;

  const _Tag({this.icon, required this.label, required this.background, required this.foreground});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(color: foreground);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: foreground), const SizedBox(width: 4)],
          Flexible(
            child: Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}
