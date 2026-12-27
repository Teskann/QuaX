import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/main.dart';

Future<void> _pumpApp(WidgetTester tester, {double textScale = 1}) async {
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
          optionTextScaleFactor: textScale,
          optionOnboardingDone: false,
        },
      ),
      child: const FritterApp(onboarding: true),
    ),
  );

  // The app replaces the error widget, which the tests want back
  ErrorWidget.builder = errorBuilder;
}

BuildContext _pages(WidgetTester tester) => tester.element(find.byType(Navigator).first);

Future<void> _closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  // Closing the onboarding fails without the models of the app, which this test leaves out
  tester.takeException();
}

/// The theme of the app in its first frame.
Future<ThemeData> _firstTheme(WidgetTester tester) async {
  await _pumpApp(tester);
  final theme = Theme.of(_pages(tester));
  await _closeApp(tester);
  return theme;
}

void main() {
  testWidgets('Should be dark from the first frame', (tester) async {
    final theme = await _firstTheme(tester);

    expect(theme.brightness, Brightness.dark, reason: 'The app should not flash in light when it opens');
  });

  testWidgets('Should draw the page that opens as it loads, over a still picture of the one it covers', (tester) async {
    await _pumpApp(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    Future<void> open(String page) async {
      navigator.push(MaterialPageRoute<void>(builder: (_) => Text(page)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    await open('covered');
    await tester.pump(const Duration(seconds: 1));
    await open('opened');
    bool isPicture(String page) => tester
        .widgetList<SnapshotWidget>(find.ancestor(of: find.text(page), matching: find.byType(SnapshotWidget)))
        .any((snapshot) => snapshot.controller.allowSnapshotting);
    final (opened, covered) = (isPicture('opened'), isPicture('covered'));
    await tester.pump(const Duration(seconds: 1));
    await _closeApp(tester);

    expect(opened, isFalse, reason: 'A picture taken before the page loads would leave it empty');
    expect(covered, isTrue, reason: 'Drawing the covered page again at each frame makes openings lag');
  });

  testWidgets('Should not draw the page that opens through a transparent layer', (tester) async {
    await _pumpApp(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => const Text('opened')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final opacities = tester
        .widgetList<FadeTransition>(find.ancestor(of: find.text('opened'), matching: find.byType(FadeTransition)))
        .map((fade) => fade.opacity.value)
        .toSet();
    await tester.pump(const Duration(seconds: 1));
    await _closeApp(tester);

    expect(opacities, {1}, reason: 'Drawing a whole page through a transparent layer at each frame makes openings lag');
  });

  testWidgets('Should not build the theme again at each step of the keyboard', (tester) async {
    addTearDown(tester.view.reset);
    await _pumpApp(tester);
    final theme = Theme.of(_pages(tester));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    final themeWithKeyboard = Theme.of(_pages(tester));
    await _closeApp(tester);

    expect(
      themeWithKeyboard,
      same(theme),
      reason: 'A new theme rebuilds every open page, which makes the keyboard lag',
    );
  });

  testWidgets('Should apply the text size of the settings on top of the one of the device', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpApp(tester, textScale: 1.2);
    final scale = MediaQuery.textScalerOf(_pages(tester)).scale(10);
    await _closeApp(tester);

    expect(scale, moreOrLessEquals(18), reason: 'Both text sizes should add up');
  });
}
