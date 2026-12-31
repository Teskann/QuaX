import 'dart:io';

import 'package:android_file_picker/android_file_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/utils/download_folder.dart';
import 'package:quax/utils/downloads.dart';

import '../helpers/fake_folder_picker.dart';

const _folder = 'content://com.android.externalstorage.documents/tree/primary%3ASniper%2FSync';
const _lostFolder = 'content://com.android.externalstorage.documents/tree/primary%3ALost';

/// Android lets the app write to [_folder] only. The user picks [picked], or cancels when it is null.
({FakeFolderPicker picker, List<String> saved}) _mockAndroid({String? picked}) {
  final saved = <String>[];
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path);
  messenger.setMockMethodCallHandler(const MethodChannel('download_folder'), (call) async {
    final {'folder': String folder} = call.arguments as Map;
    if (call.method == 'canWrite') return folder == _folder;
    final content = File(call.arguments['sourcePath'] as String).readAsStringSync();
    saved.add('$folder/${call.arguments['fileName']}: $content');
    return null;
  });
  final picker = FakeFolderPicker(picked);
  FilePickerPlatform.instance = picker;
  return (picker: picker, saved: saved);
}

PrefServiceCache _prefsSavingTo(String folder) =>
    PrefServiceCache(defaults: {optionDownloadType: optionDownloadTypeDirectory, optionDownloadPath: folder});

final _photo = Uint8List.fromList('photo'.codeUnits);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Should save to the folder of the settings without asking', () async {
    final android = _mockAndroid();
    final prefs = _prefsSavingTo(_folder);

    expect(await prepareDownloadFolder(prefs), isTrue, reason: 'Android lets QuaX write to the folder');
    await saveToDownloads(prefs, 'a/b.jpg', bytes: _photo);

    expect(android.saved, ['$_folder/a_b.jpg: photo'], reason: 'The file goes to the folder, under a safe name');
    expect(android.picker.options, isNull, reason: 'The user already picked the folder');
  });

  for (final (name, folder) in [('Android refuses', _lostFolder), ('an older version saved as a path', '/Sniper')]) {
    test('Should ask again for a folder $name, and remember the answer', () async {
      final android = _mockAndroid(picked: _folder);
      final prefs = _prefsSavingTo(folder);

      expect(await prepareDownloadFolder(prefs), isTrue, reason: 'The user picked another folder');
      await saveToDownloads(prefs, 'b.jpg', bytes: _photo);

      expect(android.saved, ['$_folder/b.jpg: photo'], reason: 'The download ends in the folder just picked');
      expect(prefs.get(optionDownloadPath), _folder, reason: 'The next download should not ask again');
      final options = (android.picker.options as FilePickerAndroidOptions).safOptions;
      expect(options.grant, AndroidSAFGrant.lifetime, reason: 'The access would be lost at the next launch');
      expect(options.accessMode, AndroidSAFAccessMode.readWrite, reason: 'QuaX saves files there');
    });
  }

  test('Should not start a download when the user cancels', () async {
    _mockAndroid();
    final prefs = _prefsSavingTo(_lostFolder);

    expect(await prepareDownloadFolder(prefs), isFalse, reason: 'There is no folder to save to');
    expect(await pickBatchDestination(prefs), isNull, reason: 'The picker should not open for each media of a post');
  });

  test('Should save a whole batch to the folder it started with', () async {
    final android = _mockAndroid();
    final prefs = _prefsSavingTo(_folder);
    final save = await pickBatchDestination(prefs);
    await prefs.set(optionDownloadType, optionDownloadTypeAsk);

    await save!('b.jpg', Response('photo', 200));

    expect(android.saved, ['$_folder/b.jpg: photo'], reason: 'A change of the settings applies to the next downloads');
  });

  test('Should show the path of the folder in the settings', () {
    expect(downloadFolderLabel(_folder), 'Sniper/Sync', reason: 'Nobody can read a content:// URI');
    expect(downloadFolderLabel('content://documents/tree/primary%3A'), 'primary:',
        reason: 'The root of the storage, on old versions of Android, should not show as nothing');
    expect(downloadFolderLabel('/storage/Sniper'), '/storage/Sniper', reason: 'A path is already readable');
  });
}
