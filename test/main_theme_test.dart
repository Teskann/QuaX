import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/main.dart';

/// The theme of the app in its first frame.
Future<ThemeData> _firstTheme(WidgetTester tester) async {
  final errorBuilder = ErrorWidget.builder;
  await tester.pumpWidget(
    PrefService(
      service: PrefServiceCache(
        defaults: {
          optionLocale: 'en',
          optionThemeMode: 'dark',
          optionThemeColor: 'accent',
          optionThemeTrueBlack: false,
          optionDisableAnimations: false,
          optionShouldCheckForUpdates: false,
          optionDisableScreenshots: false,
          optionTextScaleFactor: 1.0,
          optionOnboardingDone: false,
        },
      ),
      child: const FritterApp(onboarding: true),
    ),
  );

  // The app replaces the error widget, which the tests want back
  ErrorWidget.builder = errorBuilder;
  final theme = Theme.of(tester.element(find.byType(Navigator).first));

  await tester.pumpWidget(const SizedBox());
  // Closing the onboarding fails without the models of the app, which this test leaves out
  tester.takeException();
  return theme;
}

void main() {
  testWidgets('Should be dark from the first frame', (tester) async {
    final theme = await _firstTheme(tester);

    expect(theme.brightness, Brightness.dark, reason: 'The app should not flash in light when it opens');
  });

  testWidgets('Should keep the skeletons moving while their page opens', (tester) async {
    final theme = await _firstTheme(tester);

    final transition = theme.pageTransitionsTheme.builders[TargetPlatform.android];
    expect(
      (transition as PredictiveBackPageTransitionsBuilder).allowSnapshotting,
      isFalse,
      reason: 'A still picture of the page would freeze the light of its skeletons',
    );
  });
}
