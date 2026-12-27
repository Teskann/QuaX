import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/errors.dart';

class MissingScreen extends StatelessWidget {
  const MissingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: StatusCard(
          icon: Icons.tab_unselected,
          level: StatusLevel.neutral,
          title: L10n.of(context).missing_page,
          details: L10n.of(context).two_home_pages_required,
          actions: [
            FilledButton(
              onPressed: () => Navigator.pushNamed(context, routeSettingsHome),
              child: Text(L10n.of(context).choose_pages),
            ),
          ],
        ),
      ),
    );
  }
}
