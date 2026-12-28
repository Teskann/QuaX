import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/utils/urls.dart';

class UnsupportedLinkDialog extends StatelessWidget {
  final Uri link;

  const UnsupportedLinkDialog({super.key, required this.link});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      icon: const Icon(Icons.error),
      title: Text(l10n.unable_to_open_link),
      content: Text(l10n.unable_to_open_link_details),
      actions: [
        TextButton(
          onPressed: () => reportBug(context,
              prefix: (l10n) => l10n.unable_to_open_link, error: 'Unsupported link: $link', stackTrace: null),
          child: Text(l10n.report),
        ),
        FilledButton(
          onPressed: () {
            openInDefaultBrowser('$link');
            Navigator.of(context).pop();
          },
          child: Text(l10n.open_in_browser),
        ),
      ],
    );
  }
}
