import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/app_theme.dart';

void main() {
  test('Should only apply true black to the dark theme', () {
    ThemeData themeOf(Brightness brightness) =>
        appThemeOf(brightness: brightness, accent: Colors.blue, trueBlack: true);

    expect(themeOf(Brightness.dark).colorScheme.surface, Colors.black, reason: 'The user asked for true black');
    expect(themeOf(Brightness.light).colorScheme.surface, Colors.white,
        reason: 'The dark text of the light theme cannot be read on black');
  });

  test('Should darken the page behind dialogs and sheets alike', () {
    final theme = appThemeOf(brightness: Brightness.dark, accent: Colors.blue);

    expect(theme.dialogTheme.barrierColor, isNotNull, reason: 'The gray buttons behind a dialog would blend with it');
    expect(theme.bottomSheetTheme.modalBarrierColor, theme.dialogTheme.barrierColor,
        reason: 'A sheet covers the page like a dialog does');
  });
}
