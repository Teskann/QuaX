import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _urlLauncherChannel = MethodChannel('plugins.flutter.io/url_launcher');

/// Catches the links the app opens during the test, instead of launching the browser.
List<String> recordOpenedLinks() {
  final opened = <String>[];
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_urlLauncherChannel, (call) async {
    opened.add((call.arguments as Map)['url'] as String);
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_urlLauncherChannel, null));
  return opened;
}
