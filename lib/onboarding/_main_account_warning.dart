import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/action_row.dart';
import 'package:quax/ui/app_theme.dart';

class MainAccountWarning extends StatelessWidget {
  const MainAccountWarning({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            CircleAvatar(
              backgroundColor: colors.warning.withValues(alpha: 0.14),
              child: Icon(Icons.warning_amber_rounded, color: colors.warning),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(l10n.main_account_warning_title, style: rowTitleStyle.copyWith(fontWeight: FontWeight.w600)),
                  Text(
                    l10n.main_account_warning_details,
                    style: TextStyle(fontSize: 14, height: 1.4, color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
