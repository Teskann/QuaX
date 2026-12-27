import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/system_bar_fade.dart';

void main() {
  testWidgets('Should cover only the navigation bar of Android, and let taps through', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(bottom: 48)),
          child: SystemBarFade(
            color: Colors.white,
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++),
          ),
        ),
      ),
    );

    final fade = find.descendant(
      of: find.byType(SystemBarFade),
      matching: find.byWidgetPredicate((w) => w is DecoratedBox && (w.decoration as BoxDecoration).gradient != null),
    );
    final screen = tester.getRect(find.byType(SystemBarFade));
    expect(
      tester.getRect(fade),
      Rect.fromLTRB(screen.left, screen.bottom - 48, screen.right, screen.bottom),
      reason: 'The fade should not hide the content above the buttons of Android',
    );

    await tester.tapAt(Offset(screen.center.dx, screen.bottom - 20));
    expect(taps, 1, reason: 'What is behind the bar should still react to a tap');
  });

  testWidgets('Should hide what scrolls behind the clock', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.only(top: 32)),
          child: StatusBarCover(child: SizedBox.expand()),
        ),
      ),
    );

    final cover = find.descendant(of: find.byType(StatusBarCover), matching: find.byType(ColoredBox));
    final screen = tester.getRect(find.byType(StatusBarCover));
    expect(
      tester.getRect(cover),
      Rect.fromLTRB(screen.left, 0, screen.right, 32),
      reason: 'The clock should stay readable, and the page below it should stay visible',
    );
  });
}
