import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/tweet_context_scope.dart';
import 'package:quax/ui/errors.dart';

/// Stands for sensitive content, until the user asks to see it.
class SensitiveNotice extends StatelessWidget {
  final String details;
  final EdgeInsetsGeometry margin;

  const SensitiveNotice({super.key, required this.details, this.margin = const EdgeInsets.all(12)});

  @override
  Widget build(BuildContext context) => StatusCard(
    icon: Icons.visibility_off_outlined,
    level: StatusLevel.neutral,
    title: L10n.of(context).possibly_sensitive,
    details: details,
    margin: margin,
    actions: [
      FilledButton(
        onPressed: () => context.read<TweetContextState>().setHideSensitive(false),
        child: Text(L10n.of(context).yes_please),
      ),
    ],
  );
}
