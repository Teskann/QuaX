import 'package:auto_direction/auto_direction.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/utils/rich_text.dart';

class CommunityNote extends StatelessWidget {
  final String text;
  final List<RichTextPart> parts;

  const CommunityNote({super.key, required this.text, required this.parts});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return AttachmentBlock(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.group_rounded, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  L10n.of(context).community_notes_header,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          AutoDirection(
            text: text,
            child: SelectableText.rich(
              TextSpan(
                children: displayRichText(parts, linkStyle(context)),
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
