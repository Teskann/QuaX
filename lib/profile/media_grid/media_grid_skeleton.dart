import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// The shapes of medias, in as many columns as the user chose.
class MediaGridSkeleton extends StatelessWidget {
  static const _aspectRatios = [1.0, 0.75, 1.33, 0.8, 1.0, 0.56, 1.2];
  static const _rows = 12;

  const MediaGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final columns = PrefService.of(context).get<int>(optionMediaGridColumns) ?? 3;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: List.generate(columns, (column) => Expanded(child: _column(column))),
    );
  }

  Widget _column(int column) => Column(
    spacing: 2,
    children: List.generate(
      _rows,
      (row) => AspectRatio(
        aspectRatio: _aspectRatios[(row + column * 3) % _aspectRatios.length],
        child: const Bone(uniRadius: 8),
      ),
    ),
  );
}
