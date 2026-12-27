import 'package:material_ui/material_ui.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/pills.dart';

/// Opens the settings, at the end of the bar of each page of the home screen.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 8),
    child: DiscButton(
      icon: Icons.settings_outlined,
      label: L10n.of(context).settings,
      onPressed: () => Navigator.pushNamed(context, routeSettings),
    ),
  );
}

/// The title of a page of the home screen.
class HomePageTitle extends StatelessWidget {
  final String title;

  const HomePageTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) =>
      Text(title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -0.5));
}
