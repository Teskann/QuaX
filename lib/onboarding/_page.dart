import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/onboarding/onboarding_model.dart';
import 'package:quax/ui/busy_bar.dart';
import 'package:quax/ui/stacked_buttons.dart';

/// One step of the onboarding: its explanation, then [content] and the buttons to move on.
///
/// On a phone held upright, everything is in one column with a full-width button per row. On a wider screen held
/// sideways, the explanation goes on the left and the content on the right, with the buttons on one row, as there is
/// little height. A tablet held upright keeps one column, not wider than [_maxColumnWidth].
class OnboardingPage extends StatelessWidget {
  static const _maxColumnWidth = 600.0;
  static const _maxWidth = 1200.0;

  final OnboardingModel model;
  final Widget? illustration;
  final String title;
  final Widget? text;
  final List<Widget> content;
  final List<Widget> actions;
  final bool busy;

  const OnboardingPage({
    super.key,
    required this.model,
    this.illustration,
    required this.title,
    this.text,
    this.content = const [],
    this.actions = const [],
    this.busy = false,
  });

  /// Whether the screen is short, such as a phone held sideways, where the header has to leave room for the rest
  static bool isShort(BuildContext context) => MediaQuery.sizeOf(context).height < 500;

  Widget _header(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (illustration != null) ...[illustration!, const SizedBox(height: 24)],
        Text(
          title,
          style: const TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.5),
        ),
        if (text != null) ...[
          const SizedBox(height: 10),
          DefaultTextStyle.merge(
            style: TextStyle(fontSize: 16, height: 1.4, color: colors.onSurfaceVariant),
            child: text!,
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  /// As high without its button, so that the title stays in place from one step to the next
  Widget _topBar(BuildContext context) => Container(
    height: 48,
    alignment: AlignmentDirectional.centerStart,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: model.state.canGoBack
        ? IconButton(
            tooltip: L10n.of(context).back,
            onPressed: busy ? null : model.back,
            icon: const Icon(Icons.arrow_back),
          )
        : null,
  );

  /// The main action at the end, where the eye ends up. They go on two lines when they don't fit on one.
  Widget _buttonRow() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      alignment: AlignmentDirectional.centerEnd,
      child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions.reversed.toList()),
    );
  }

  Widget _scrolling(BuildContext context, List<Widget> children) =>
      ListView(padding: EdgeInsets.fromLTRB(24, isShort(context) ? 0 : 8, 24, 16), children: children);

  Widget _oneColumn(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxColumnWidth),
        child: Column(
          children: [
            BusyBar(busy: busy),
            _topBar(context),
            Expanded(child: _scrolling(context, [_header(context), ...content])),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: StackedButtons(children: actions),
            ),
          ],
        ),
      ),
    );
  }

  /// The buttons run under both sides, like in the Android setup wizard, so that long ones still fit on one row
  Widget _sideBySide(BuildContext context) {
    return Column(
      children: [
        BusyBar(busy: busy),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxWidth),
              child: Column(
                children: [
                  _topBar(context),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _scrolling(context, [_header(context)])),
                        Expanded(child: _scrolling(context, content)),
                      ],
                    ),
                  ),
                  _buttonRow(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) =>
              constraints.maxWidth >= _maxColumnWidth && constraints.maxWidth > constraints.maxHeight
              ? _sideBySide(context)
              : _oneColumn(context),
        ),
      ),
    );
  }
}
