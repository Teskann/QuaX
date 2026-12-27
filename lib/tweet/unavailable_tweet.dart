import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/utils/urls.dart';

/// Stands for a post X does not show. Its captures can be searched in the Wayback Machine when its author is known
class UnavailableTweetCard extends StatelessWidget {
  /// Why X does not show the post, when it says
  final String? reason;
  final String? screenName;
  final String? id;
  final EdgeInsetsGeometry margin;

  const UnavailableTweetCard({
    super.key,
    this.reason,
    this.screenName,
    this.id,
    this.margin = const EdgeInsets.all(12),
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final screenName = this.screenName;
    final id = this.id;

    return AttachmentBlock(
      margin: margin,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Icon(Icons.hide_source, size: 18, color: muted),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(l10n.tweet_unavailable, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                Text(
                  reason ?? l10n.tweet_unavailable_no_reason,
                  style: TextStyle(fontSize: 13, height: 1.35, color: muted),
                ),
                if (screenName != null && id != null)
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => openUri(context, waybackSearchUri(screenName, id).toString()),
                    child: Text(l10n.search_web_archive, style: linkStyle(context).copyWith(fontSize: 13)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
