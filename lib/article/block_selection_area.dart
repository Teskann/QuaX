import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:material_ui/material_ui.dart';

/// Makes the texts of [child] selectable together, and copies each of them on its own line.
class BlockSelectionArea extends StatefulWidget {
  final Widget child;

  const BlockSelectionArea({super.key, required this.child});

  @override
  State<BlockSelectionArea> createState() => _BlockSelectionAreaState();
}

class _BlockSelectionAreaState extends State<BlockSelectionArea> {
  final _selection = _LinePerText();

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: SelectionContainer(delegate: _selection, child: widget.child),
  );
}

class _LinePerText extends StaticSelectionContainerDelegate {
  @override
  SelectedContent? getSelectedContent() {
    final texts = selectables.map((text) => text.getSelectedContent()?.plainText).nonNulls;
    return texts.isEmpty ? null : SelectedContent(plainText: texts.join('\n'));
  }
}
