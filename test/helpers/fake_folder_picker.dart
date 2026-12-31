import 'package:file_picker/file_picker.dart';

/// Picks [folder], or cancels when it is null.
class FakeFolderPicker extends FilePickerPlatform {
  final String? folder;
  AndroidOptions? options;

  FakeFolderPicker(this.folder);

  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    options = androidOptions;
    return folder == null ? null : Uri.parse(folder!);
  }
}
