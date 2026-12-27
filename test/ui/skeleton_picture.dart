import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/ui/skeleton.dart';

/// How much of the skeleton still shows over the content that replaced it, from 0 to 1.
double skeletonOverContent(WidgetTester tester) {
  final picture = tester.widget<RawImage>(
    find.descendant(
      of: find.byType(FadeFromSkeleton),
      matching: find.byWidgetPredicate((widget) => widget is RawImage && widget.opacity != null),
    ),
  );
  return picture.image == null ? 0 : picture.opacity!.value;
}
