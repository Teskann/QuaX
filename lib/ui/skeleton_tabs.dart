import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// The shape of a tab bar.
class SkeletonTabs extends StatelessWidget {
  final int count;

  const SkeletonTabs({super.key, required this.count});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: kTextTabBarHeight,
    child: Row(children: List.filled(count, Expanded(child: Center(child: Text(BoneMock.chars(5)))))),
  );
}
