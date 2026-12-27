import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/ui/system_bar_fade.dart';

class ExpandableTweetText extends StatefulWidget {
  final List<InlineSpan> textSpans;
  final VoidCallback? onTap;
  final int? maxLines;

  /// The color behind the text, which its last line fades into. By default, the one of the page or of the quoted post.
  final Color? background;

  const ExpandableTweetText({super.key, required this.textSpans, this.onTap, this.maxLines = 8, this.background});

  @override
  ExpandableTweetTextState createState() => ExpandableTweetTextState();
}

class ExpandableTweetTextState extends State<ExpandableTweetText> {
  bool _isExpanded = false;

  bool _textIsTruncated(double maxWidth) {
    if (!mounted) return false;

    if (widget.maxLines == null) return false;

    final painter = TextPainter(
      text: TextSpan(style: DefaultTextStyle.of(context).style, children: widget.textSpans),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    );

    painter.layout(maxWidth: maxWidth);
    final res = painter.computeLineMetrics().length > widget.maxLines!;
    painter.dispose();

    return res;
  }

  Widget _fade(BuildContext context) {
    final background = widget.background ?? AttachmentBlock.backgroundOf(context);
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: fadeInto(background, stops: const [0.8, 1])),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isFolded = !_isExpanded && _textIsTruncated(constraints.maxWidth);
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  SelectableText.rich(
                    TextSpan(children: widget.textSpans),
                    scrollPhysics: NeverScrollableScrollPhysics(),
                    maxLines: isFolded ? widget.maxLines : null,
                    onTap: widget.onTap,
                  ),
                  if (isFolded) Positioned.fill(child: _fade(context)),
                ],
              ),
              if (isFolded)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _isExpanded = true;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(L10n.of(context).clickToShowMore, style: linkStyle(context)),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
