import 'package:material_ui/material_ui.dart';

/// Stays built while it is off screen, as building long content again makes the swipes and the scroll freeze.
class KeptAlive extends StatefulWidget {
  final Widget child;

  const KeptAlive({super.key, required this.child});

  @override
  State<KeptAlive> createState() => _KeptAliveState();
}

class _KeptAliveState extends State<KeptAlive> with AutomaticKeepAliveClientMixin<KeptAlive> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
