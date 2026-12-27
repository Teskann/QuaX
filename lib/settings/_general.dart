import 'package:material_ui/material_ui.dart';
import 'package:flutter_localized_locales/flutter_localized_locales.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/home/home_feeds.dart';
import 'package:quax/home/home_screen.dart';
import 'package:quax/profile/profile.dart';
import 'package:quax/utils/iterables.dart';
import 'package:logging/logging.dart';
import 'package:pref/pref.dart';
import 'package:quax/ui/choice_pref.dart';
import 'package:quax/ui/labeled_pref.dart';

class SettingLocale {
  final String code;
  final String name;

  SettingLocale(this.code, this.name);

  factory SettingLocale.fromLocale(Locale locale) {
    var code = locale.toLanguageTag().replaceAll('-', '_');
    var name = LocaleNamesLocalizationsDelegate.nativeLocaleNames[code] ?? code;

    return SettingLocale(code, name);
  }
}

Widget languagePicker() => ChoicePref<String>(
  title: L10n.current.language,
  subtitle: L10n.current.language_subtitle,
  pref: optionLocale,
  choices: {
    optionLocaleDefault: L10n.current.system,
    for (final locale
        in L10n.delegate.supportedLocales
            .map(SettingLocale.fromLocale)
            .sorted((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())))
      locale.code: locale.name,
  },
);

class SettingsGeneralFragment extends StatelessWidget {
  static final log = Logger('SettingsGeneralFragment');

  const SettingsGeneralFragment({super.key});

  PrefDialog _createShareBaseDialog(BuildContext context, BasePrefService prefs) {
    final controller = TextEditingController(text: prefs.get(optionShareBaseUrl));

    return PrefDialog(
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(L10n.of(context).cancel)),
          FilledButton(
              onPressed: () async {
                await prefs.set(optionShareBaseUrl, controller.text);

                if (context.mounted) {
                  Navigator.pop(context);
                }
              },
              child: Text(L10n.of(context).save))
        ],
        title: Text(L10n.of(context).share_base_url),
        children: [
          SizedBox(
            width: MediaQuery.sizeOf(context).width,
            child: TextFormField(
              controller: controller,
              decoration: const InputDecoration(hintText: 'https://x.com'),
            ),
          )
        ]);
  }

  @override
  Widget build(BuildContext context) {
    var prefs = PrefService.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(L10n.current.general)),
      body: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ListView(children: [
          languagePicker(),
          LabeledPref(
            child: PrefSwitch(
              title: Text(L10n.of(context).should_check_for_updates_label),
              pref: optionShouldCheckForUpdates,
              subtitle: Text(L10n.of(context).should_check_for_updates_description),
            ),
          ),
          LabeledPref(
            child: PrefSwitch(
              title: Text(L10n.of(context).option_confirm_close_label),
              subtitle: Text(L10n.of(context).option_confirm_close_description),
              pref: optionConfirmClose,
            ),
          ),
          LabeledPref(
            child: PrefSwitch(
              title: Text(L10n.of(context).option_open_links_in_embedded_browser_label),
              subtitle: Text(L10n.of(context).option_open_links_in_embedded_browser_description),
              pref: optionOpenLinksInEmbeddedBrowser,
            ),
          ),
          LabeledPref(
            child: PrefSwitch(
              title: Text(L10n.of(context).disable_screenshots),
              subtitle: Text(L10n.of(context).disable_screenshots_hint),
              pref: optionDisableScreenshots,
            ),
          ),
          ChoicePref<String>(
            title: L10n.of(context).default_tab,
            subtitle: L10n.of(context).which_tab_is_shown_when_the_app_opens,
            pref: optionHomeInitialTab,
            choices: {for (final tab in defaultHomePages) tab.id: tab.titleBuilder(context)},
          ),
          ChoicePref<String>(
            title: L10n.of(context).default_feed_tab,
            subtitle: L10n.of(context).default_feed_tab_description,
            pref: optionHomeDefaultFeedTab,
            choices: {for (final tab in feedTabs) tab.id.name: tab.titleBuilder(context)},
          ),
          ChoicePref<String>(
            title: L10n.of(context).default_profile_tab,
            subtitle: L10n.of(context).default_profile_tab_description,
            pref: optionDefaultProfileTab,
            choices: {for (final tab in profileTabs) tab.id.name: tab.titleBuilder(context)},
          ),
          PrefDialogButton(
            title: Text(L10n.of(context).share_base_url),
            subtitle: Text(L10n.of(context).share_base_url_description),
            dialog: _createShareBaseDialog(context, prefs),
          ),
        ]),
      ),
    );
  }
}
