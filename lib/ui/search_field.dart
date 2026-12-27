import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';

/// The search bar of every page: a magnifier, or an arrow to leave the search with [onBack], then the text, a cross
/// that clears it and the [trailing] buttons.
class SearchField extends StatefulWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hint;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onBack;
  final Widget? trailing;

  const SearchField({
    super.key,
    this.controller,
    this.focusNode,
    this.hint,
    this.autofocus = false,
    this.onChanged,
    this.onSubmitted,
    this.onBack,
    this.trailing,
  });

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final _controller = widget.controller ?? TextEditingController();

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onChanged?.call('');
    widget.focusNode?.requestFocus();
  }

  Widget _leading(L10n l10n, Color muted) => switch (widget.onBack) {
    final onBack? => IconButton(icon: const Icon(Icons.arrow_back), tooltip: l10n.back, onPressed: onBack),
    null => SizedBox.square(dimension: 40, child: Icon(Icons.search, color: muted)),
  };

  Widget _clearButton(L10n l10n, Color muted) => ValueListenableBuilder(
    valueListenable: _controller,
    builder: (_, value, _) => value.text.isEmpty
        ? const SizedBox.shrink()
        : IconButton(icon: const Icon(Icons.clear), color: muted, tooltip: l10n.clear, onPressed: _clear),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Theme(
      // The bar is already gray, so its text needs no field of its own
      data: Theme.of(context).copyWith(inputDecorationTheme: const InputDecorationThemeData()),
      child: IconTheme.merge(
        data: const IconThemeData(size: 20),
        child: IconButtonTheme(
          data: IconButtonThemeData(
            style: IconButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              iconSize: 20,
              fixedSize: const Size.square(40),
              minimumSize: Size.zero,
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
          child: SearchBar(
            controller: _controller,
            focusNode: widget.focusNode,
            autoFocus: widget.autofocus,
            textInputAction: TextInputAction.search,
            hintText: widget.hint ?? l10n.search,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            leading: _leading(l10n, muted),
            trailing: [_clearButton(l10n, muted), ?widget.trailing],
          ),
        ),
      ),
    );
  }
}
