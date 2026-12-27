import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/page_tab_bar.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// The shape of a tab bar.
class SkeletonTabs extends StatelessWidget {
  final int count;

  const SkeletonTabs({super.key, required this.count});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: PageTabBar.height,
    child: ListView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      children: List.filled(
        count,
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Center(child: Bone.text(words: 1, fontSize: 15)),
        ),
      ),
    ),
  );
}
