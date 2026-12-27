import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:quax/utils/text_width.dart';

/// The tabs of a page: their names, with a line under the one shown.
class PageTabBar extends StatelessWidget implements PreferredSizeWidget {
  final TabController? controller;
  final List<Widget> labels;
  final ValueChanged<int>? onTap;

  /// The space on each side of a name.
  final double labelPadding;

  const PageTabBar({super.key, this.controller, required this.labels, this.onTap, this.labelPadding = minLabelPadding});

  static const double height = 48;
  static const double minLabelPadding = 12;
  static const double sidePadding = 4;
  static const double _lineHeight = 3;

  /// The same for every tab: a weight that changes during a swipe lays the names out again at each frame.
  static const nameStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);

  @override
  Size get preferredSize => const Size.fromHeight(height);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TabBar(
      controller: controller,
      onTap: onTap,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: const EdgeInsets.symmetric(horizontal: sidePadding),
      labelPadding: EdgeInsets.symmetric(horizontal: labelPadding),
      labelStyle: nameStyle,
      labelColor: colors.onSurface,
      unselectedLabelColor: colors.onSurfaceVariant,
      indicatorWeight: _lineHeight,
      dividerColor: colors.surfaceContainerHigh,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      tabs: [for (final label in labels) Tab(height: height - _lineHeight, child: label)],
    );
  }
}

/// Tabs that share the whole width, or scroll when they do not fit in it.
class FullWidthTabBar extends StatelessWidget implements PreferredSizeWidget {
  final TabController? controller;
  final List<String> names;

  const FullWidthTabBar({super.key, this.controller, required this.names});

  @override
  Size get preferredSize => const Size.fromHeight(PageTabBar.height);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => PageTabBar(
      controller: controller,
      labels: [for (final name in names) Text(name)],
      labelPadding: _paddingToFill(context, constraints.maxWidth),
    ),
  );

  double _paddingToFill(BuildContext context, double width) {
    final namesWidth = names.fold(0.0, (sum, name) => sum + textWidth(context, name, PageTabBar.nameStyle));
    final free = width - 2 * PageTabBar.sidePadding - namesWidth;
    return max(PageTabBar.minLabelPadding, free / names.length / 2);
  }
}
