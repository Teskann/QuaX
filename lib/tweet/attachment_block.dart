import 'package:material_ui/material_ui.dart';
import 'package:quax/utils/urls.dart';

const cardRadius = BorderRadius.all(Radius.circular(8));

/// The space between the text of a post and what is attached to it.
const attachmentMargin = EdgeInsets.only(top: 10);

/// The only box of a post: whatever is attached to it, a quote or a link for instance, sits in one.
/// In a quote it draws no box of its own, so that boxes never nest.
class AttachmentBlock extends StatelessWidget {
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Widget child;

  const AttachmentBlock({
    super.key,
    this.onTap,
    this.padding = EdgeInsets.zero,
    this.margin = attachmentMargin,
    required this.child,
  });

  static bool isIn(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_InBlock>() != null;

  /// The color behind the content of a post, quoted or not.
  static Color backgroundOf(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return isIn(context) ? colors.surfaceContainerLow : colors.surface;
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: margin,
    child: Material(
      color: isIn(context) ? Colors.transparent : Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: cardRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: isIn(context) ? EdgeInsets.zero : padding,
          child: _InBlock(child: child),
        ),
      ),
    ),
  );
}

class _InBlock extends InheritedWidget {
  const _InBlock({required super.child});

  @override
  bool updateShouldNotify(_InBlock oldWidget) => false;
}

/// The media of a small link are laid out at this width, then cut to a square. Pictures are decoded at the width they are
/// laid out at, so a wide one would be blurry at the width of the square.
const _thumbnailLayoutWidth = 200.0;

/// A link: its [media] above its title, or beside it when the media is [small] or the link is in a quote.
class LinkCard extends StatelessWidget {
  final String? url;
  final Widget? media;
  final bool small;
  final String title;
  final String? description;
  final String? site;

  const LinkCard({
    super.key,
    required this.url,
    required this.media,
    this.small = false,
    required this.title,
    this.description,
    this.site,
  });

  @override
  Widget build(BuildContext context) {
    final media = this.media;
    final url = this.url;
    final onTap = url == null ? null : () => openUri(context, url);
    final quoted = AttachmentBlock.isIn(context);
    if (!small && !quoted) {
      return AttachmentBlock(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?media,
            Padding(padding: const EdgeInsets.all(12), child: _details(context, description)),
          ],
        ),
      );
    }
    return AttachmentBlock(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          if (media != null) ...[
            SizedBox.square(
              dimension: quoted ? 52 : 64,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(width: _thumbnailLayoutWidth, child: media),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(child: _details(context, null)),
        ],
      ),
    );
  }

  Widget _details(BuildContext context, String? description) {
    final muted = TextStyle(fontSize: 13, height: 1.35, color: Theme.of(context).colorScheme.onSurfaceVariant);
    final site = this.site;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w500),
        ),
        if (description != null && description.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(description, maxLines: 2, overflow: TextOverflow.ellipsis, style: muted),
          ),
        if (site != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(site, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
          ),
      ],
    );
  }
}
