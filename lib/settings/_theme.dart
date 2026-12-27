import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:pref/pref.dart';
import 'package:quax/ui/choice_pref.dart';
import 'package:quax/ui/labeled_pref.dart';
import 'package:quax/ui/theme_color_picker.dart';

class SettingsThemeFragment extends StatelessWidget {
  const SettingsThemeFragment({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(L10n.current.theme)),
      body: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ListView(
          children: [
            ChoicePref<String>(
              title: L10n.of(context).theme_mode,
              pref: optionThemeMode,
              choices: {
                'system': L10n.of(context).system,
                'light': L10n.of(context).light,
                'dark': L10n.of(context).dark,
              },
            ),
            ListTile(
              title: Text(L10n.of(context).color),
              subtitle: const Padding(padding: EdgeInsets.only(top: 12, bottom: 8), child: ThemeColorPicker()),
            ),
            const TrueBlackPref(),
            LabeledPref(
              child: PrefSwitch(title: Text(L10n.of(context).show_navigation_labels), pref: optionShowNavigationLabels),
            ),
          ],
        ),
      ),
    );
  }
}

class TrueBlackPref extends StatelessWidget {
  const TrueBlackPref({super.key});

  @override
  Widget build(BuildContext context) => LabeledPref(
    child: PrefSwitch(
      title: Text(L10n.of(context).true_black),
      pref: optionThemeTrueBlack,
      subtitle: Text(L10n.of(context).use_true_black_for_the_dark_mode_theme),
    ),
  );
}
