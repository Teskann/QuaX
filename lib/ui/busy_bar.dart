import 'package:material_ui/material_ui.dart';

/// Shows at the top of a page that it is working, and takes the same height once done.
class BusyBar extends StatelessWidget {
  final bool busy;

  const BusyBar({super.key, required this.busy});

  @override
  Widget build(BuildContext context) => busy
      // ignore: deprecated_member_use
      ? const LinearProgressIndicator(year2023: false)
      : const SizedBox(height: 4);
}
