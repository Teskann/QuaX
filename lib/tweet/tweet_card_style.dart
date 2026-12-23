import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';

bool _hasTrueBlackCards(BuildContext context) {
  final prefs = PrefService.of(context);
  return Theme.of(context).brightness == Brightness.dark &&
      prefs.get(optionThemeTrueBlack) &&
      prefs.get(optionThemeTrueBlackTweetCards);
}

Color? tweetCardColor(BuildContext context) {
  if (_hasTrueBlackCards(context)) return Colors.black;
  final theme = Theme.of(context);
  final colorScheme = ColorScheme.fromSeed(seedColor: theme.colorScheme.primary, brightness: theme.brightness);
  return ThemeData(colorScheme: colorScheme).cardColor;
}

/// A line between two posts, drawn only when their cards are as black as the page.
class TweetSeparator extends StatelessWidget {
  const TweetSeparator({super.key});

  @override
  Widget build(BuildContext context) => _hasTrueBlackCards(context)
      ? Divider(height: 0, thickness: 1, color: Theme.of(context).colorScheme.surfaceBright.withAlpha(150))
      : const SizedBox.shrink();
}
