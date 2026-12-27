import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:pref/pref.dart';
import 'package:quax/ui/choice_pref.dart';
import 'package:quax/ui/labeled_pref.dart';

class SettingsMediaFragment extends StatelessWidget {
  const SettingsMediaFragment({super.key});

  @override
  Widget build(BuildContext context) {
    final qualities = {
      'thumb': L10n.of(context).quality_low,
      'small': L10n.of(context).quality_medium,
      'medium': L10n.of(context).quality_high,
      'large': L10n.of(context).quality_maximum,
    };

    return Scaffold(
      appBar: AppBar(title: Text(L10n.current.media)),
      body: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: ListView(
          children: [
            LabeledPref(
              child: PrefSwitch(
                pref: optionMediaDisableAutoload,
                title: Text(L10n.of(context).load_media_manually),
                subtitle: Text(L10n.of(context).load_media_manually_description),
              ),
            ),
            ChoicePref<String>(
              title: L10n.of(context).image_quality,
              subtitle: L10n.of(context).save_bandwidth_using_smaller_images,
              pref: optionImageQuality,
              choices: qualities,
            ),
            ChoicePref<String>(
              title: L10n.of(context).video_quality,
              subtitle: L10n.of(context).video_quality_description,
              pref: optionMediaVideoQuality,
              choices: qualities,
            ),
            ChoicePref<int>(
              title: L10n.of(context).media_grid_columns,
              subtitle: L10n.of(context).media_grid_columns_description,
              pref: optionMediaGridColumns,
              choices: {
                for (final count in [1, 2, 3, 4, 5]) count: '$count',
              },
            ),
            LabeledPref(
              child: PrefSwitch(
                pref: optionMediaDefaultMute,
                title: Text(L10n.of(context).mute_videos),
                subtitle: Text(L10n.of(context).mute_video_description),
              ),
            ),
            LabeledPref(
              child: PrefSwitch(
                pref: optionMediaDefaultLoop,
                title: Text(L10n.of(context).loop_videos),
                subtitle: Text(L10n.of(context).loop_videos_description),
              ),
            ),
            LabeledPref(
              child: PrefSwitch(
                pref: optionMediaDefaultAutoPlay,
                title: Text(L10n.of(context).autoplay_videos),
                subtitle: Text(L10n.of(context).autoplay_videos_description),
              ),
            ),
            ChoicePref<int>(
              title: L10n.of(context).video_prefetch,
              subtitle: L10n.of(context).video_prefetch_description,
              pref: optionMediaVideoPrefetchSeconds,
              choices: {
                0: L10n.of(context).video_prefetch_unlimited,
                for (final seconds in [1, 5, 15, 30, 60]) seconds: L10n.of(context).video_prefetch_seconds(seconds),
              },
            ),
            LabeledPref(
              child: PrefSwitch(
                pref: optionMediaBackgroundPlayback,
                title: Text(L10n.of(context).allow_background_play),
                subtitle: Text(L10n.of(context).allow_background_play_description),
              ),
            ),
            LabeledPref(
              child: PrefSwitch(
                pref: optionMediaAllowBackgroundPlayOtherApps,
                title: Text(L10n.of(context).allow_background_play_other_apps),
                subtitle: Text(L10n.of(context).allow_background_play_other_apps_description),
              ),
            ),
            const DownloadTypeSetting(),
          ],
        ),
      ),
    );
  }
}

class DownloadTypeSetting extends StatelessWidget {
  const DownloadTypeSetting({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = PrefService.of(context);
    final downloadPath = prefs.get<String>(optionDownloadPath) ?? '';

    return Column(
      children: [
        ChoicePref<String>(
          title: L10n.current.download_handling,
          subtitle: L10n.current.download_handling_description,
          pref: optionDownloadType,
          choices: {
            optionDownloadTypeAsk: L10n.current.download_handling_type_ask,
            optionDownloadTypeDirectory: L10n.current.download_handling_type_directory,
          },
        ),
        if (prefs.get(optionDownloadType) == optionDownloadTypeDirectory)
          PrefButton(
            onTap: () async {
              // Downloads are written with dart:io, which cannot use the content:// URI of pickDirectory().
              // ignore: deprecated_member_use
              String? directoryPath = await FilePicker.getDirectoryPath();

              if (directoryPath != null) {
                prefs.set(optionDownloadPath, directoryPath);
              }
            },
            title: Text(L10n.current.download_path),
            subtitle: Text(downloadPath.isEmpty ? L10n.current.not_set : downloadPath),
            child: Text(L10n.current.choose),
          ),
      ],
    );
  }
}
