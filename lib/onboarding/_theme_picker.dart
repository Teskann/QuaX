import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/onboarding/_page.dart';
import 'package:quax/settings/_theme.dart';
import 'package:quax/ui/theme_color_picker.dart';

/// Picks the theme mode, the color and true black, applied to the whole app as soon as they are picked.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  Widget _mode(BuildContext context, BasePrefService prefs) {
    final l10n = L10n.of(context);
    return SegmentedButton<String>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: 'system', icon: const Icon(Icons.brightness_auto), label: Text(l10n.system)),
        ButtonSegment(value: 'light', icon: const Icon(Icons.light_mode), label: Text(l10n.light)),
        ButtonSegment(value: 'dark', icon: const Icon(Icons.dark_mode), label: Text(l10n.dark)),
      ],
      selected: {prefs.get<String>(optionThemeMode) ?? 'system'},
      onSelectionChanged: (selected) => prefs.set(optionThemeMode, selected.first),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = PrefService.of(context);
    final label = Theme.of(context).textTheme.titleSmall;
    final gap = OnboardingPage.isShort(context) ? 8.0 : 12.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(L10n.of(context).theme_mode, style: label),
        SizedBox(height: gap),
        _mode(context, prefs),
        SizedBox(height: gap * 2),
        Text(L10n.of(context).theme, style: label),
        SizedBox(height: gap),
        const ThemeColorPicker(),
        // True black only applies to the dark mode
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: prefs.get<String>(optionThemeMode) == 'light'
              ? const SizedBox(width: double.infinity)
              : const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: ListTileTheme(contentPadding: EdgeInsets.zero, child: TrueBlackPref()),
                ),
        ),
      ],
    );
  }
}
