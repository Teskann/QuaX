import 'package:material_ui/material_ui.dart';

/// Full-width buttons at the bottom of a page, one per row.
class StackedButtons extends StatelessWidget {
  final List<Widget> children;

  const StackedButtons({super.key, required this.children});

  @override
  Widget build(BuildContext context) => FilledButtonTheme(
    data: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: children),
  );
}
