import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/ui/color_dot.dart';

/// The accent colors, applied to the whole app as soon as one is picked.
class ThemeColorPicker extends StatelessWidget {
  const ThemeColorPicker({super.key});

  String _label(L10n l10n, AccentColor accent) => switch (accent) {
    AccentColor.blue => l10n.color_blue,
    AccentColor.green => l10n.color_green,
    AccentColor.turquoise => l10n.color_turquoise,
    AccentColor.indigo => l10n.color_indigo,
    AccentColor.violet => l10n.color_violet,
    AccentColor.pink => l10n.color_pink,
    AccentColor.red => l10n.color_red,
    AccentColor.orange => l10n.color_orange,
    AccentColor.yellow => l10n.color_yellow,
    AccentColor.white => l10n.color_white,
  };

  @override
  Widget build(BuildContext context) {
    final prefs = PrefService.of(context);
    final brightness = Theme.of(context).brightness;
    final current = AccentColor.named(prefs.get<String>(optionThemeColor));
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: [
        for (final (accent, color) in AccentColor.values.map((accent) => (accent, shownAccent(accent, brightness))))
          ColorDot(
            color: color,
            checkColor: onAccent(color),
            size: 48,
            label: _label(L10n.of(context), accent),
            selected: current == accent,
            onTap: () => prefs.set(optionThemeColor, accent.name),
          ),
      ],
    );
  }
}
