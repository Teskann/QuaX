import 'dart:io';

import 'package:android_file_picker/android_file_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';

const _channel = MethodChannel('download_folder');

/// Lets the user pick the folder of the downloads, and saves its content:// URI in the settings. Null if cancelled.
Future<String?> pickDownloadFolder(BasePrefService prefs) async {
  final folder = await FilePicker.pickDirectory(
    androidOptions: const FilePickerAndroidOptions(
      safOptions: AndroidSAFOptions(grant: AndroidSAFGrant.lifetime, accessMode: AndroidSAFAccessMode.readWrite),
    ),
  );
  if (folder == null) return null;
  await prefs.set(optionDownloadPath, '$folder');
  return '$folder';
}

Future<bool> canWriteToFolder(String folder) async =>
    // Older versions saved a path, which Android may refuse
    _isUri(folder) && await _channel.invokeMethod<bool>('canWrite', {'folder': folder}) == true;

/// Saves [bytes], or the file at [sourcePath], to [folder].
Future<void> saveToFolder(String folder, String fileName, {Uint8List? bytes, String? sourcePath}) async {
  // A big video sent as bytes would not fit in the memory Android gives to Java
  final tempFolder = bytes == null ? null : await (await getTemporaryDirectory()).createTemp('download');
  try {
    final source = tempFolder == null
        ? sourcePath
        : (await File(p.join(tempFolder.path, fileName)).writeAsBytes(bytes!)).path;
    await _channel.invokeMethod<void>('save', {'folder': folder, 'fileName': fileName, 'sourcePath': source});
  } finally {
    await tempFolder?.delete(recursive: true);
  }
}

/// The path of [folder] inside its storage, such as `Pictures/QuaX`.
String downloadFolderLabel(String folder) =>
    _isUri(folder) ? Uri.parse(folder).pathSegments.last.replaceFirst(RegExp('^primary:(?=.)'), '') : folder;

bool _isUri(String folder) => folder.startsWith('content://');
