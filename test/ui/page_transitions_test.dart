import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/settings/settings.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/ui/page_transitions.dart';
import 'package:quax/ui/system_bar_fade.dart';

import 'pump_app.dart';

Future<void> _swipeBack(WidgetTester tester, String method, [double progress = 0]) async {
  final arguments = {
    'touchOffset': [300 * progress, 300.0],
    'progress': progress,
    'swipeEdge': 0,
  };
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/backgesture',
    const StandardMethodCodec().encodeMethodCall(MethodCall(method, method.startsWith('update') || method.startsWith('start') ? arguments : null)),
    (_) {},
  );
  await tester.pump();
}

void main() {
  testWidgets('Should keep the page in sight while the back gesture goes on', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appThemeOf(
          brightness: Brightness.dark,
          accent: Colors.blue,
          pageTransitions: defaultPageTransitionsTheme,
        ),
        home: const Scaffold(body: Text('Behind')),
      ),
    );
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Opened'))));
    await tester.pumpAndSettle();

    await _swipeBack(tester, 'startBackGesture');
    await _swipeBack(tester, 'updateBackGestureProgress', 0.9);

    final opacities = tester
        .widgetList<FadeTransition>(find.ancestor(of: find.text('Opened'), matching: find.byType(FadeTransition)))
        .map((fade) => fade.opacity.value);
    expect(opacities, everyElement(greaterThan(0)), reason: 'The page should follow the finger, not vanish under it');

    await _swipeBack(tester, 'commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('Opened'), findsNothing, reason: 'The gesture closes the page');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Should fade the settings into their own background', (tester) async {
    final light = appThemeOf(
      brightness: Brightness.light,
      accent: Colors.blue,
      pageTransitions: defaultPageTransitionsTheme,
    );
    await pumpInApp(
      tester,
      Theme(
        data: light,
        child: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: const RouteSettings(name: routeSettings),
            builder: (_) => const SettingsScreen(),
          ),
        ),
      ),
    );

    final page = find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scaffold));
    final fade = find.ancestor(of: find.byType(SettingsScreen), matching: find.byType(SystemBarFade));
    expect(tester.widget<SystemBarFade>(fade.first).color, tester.widget<Scaffold>(page).backgroundColor,
        reason: 'The buttons of Android would stand on a white band under the gray page');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
