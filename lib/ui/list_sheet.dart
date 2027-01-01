import 'package:material_ui/material_ui.dart';
import 'package:quax/ui/app_theme.dart';

/// The padding of a row that ends with a checkbox, whose own margin puts it as far from the edge as the start.
const checkboxRowPadding = EdgeInsetsDirectional.only(start: 16, end: 5);

/// The same in a [ListSheet], whose rows start further from the edge.
const checkboxSheetRowPadding = EdgeInsetsDirectional.only(start: 20, end: 9);

Future<T?> showListSheet<T>(BuildContext context, WidgetBuilder builder, {bool useRootNavigator = false}) =>
    showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: useRootNavigator,
      builder: (_) => listSheetTiles(builder),
    );

/// Gives the rows of [builder] the size and the padding they have in a list sheet.
Widget listSheetTiles(WidgetBuilder builder) => ListTileTheme.merge(
  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
  minTileHeight: 48,
  minVerticalPadding: 8,
  horizontalTitleGap: 12,
  child: Builder(builder: builder),
);

class ListSheet extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  final Widget? footer;

  const ListSheet({super.key, this.title, required this.children, this.footer});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title case final title?) _Title(title),
          Flexible(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: children),
            ),
          ),
          if (footer case final footer?) ...[const Divider(), footer],
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  final String title;

  const _Title(this.title);

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    child: Text(title, style: titleStyle),
  );
}

/// The choices of a list sheet, which closes with the one picked.
class ListSheetChoices<T> extends StatefulWidget {
  final String title;
  final Map<T, String> choices;
  final T? selected;

  const ListSheetChoices({super.key, required this.title, required this.choices, required this.selected});

  @override
  State<ListSheetChoices<T>> createState() => _ListSheetChoicesState<T>();
}

class _ListSheetChoicesState<T> extends State<ListSheetChoices<T>> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final selected = _selectedKey.currentContext;
      if (selected != null) Scrollable.ensureVisible(selected, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) => ListSheet(
    title: widget.title,
    children: [
      for (final MapEntry(key: value, value: label) in widget.choices.entries)
        ListTile(
          key: value == widget.selected ? _selectedKey : null,
          title: Text(label),
          selected: value == widget.selected,
          trailing: value == widget.selected ? const Icon(Icons.check) : null,
          onTap: () => Navigator.pop(context, value),
        ),
    ],
  );
}
