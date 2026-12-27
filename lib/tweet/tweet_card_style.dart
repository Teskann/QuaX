import 'package:material_ui/material_ui.dart';

const postSideGap = 16.0;
const postTopGap = 12.0;
const postAvatarSize = 40.0;
const postAvatarGap = 12.0;
const postTextStart = postSideGap + postAvatarSize + postAvatarGap;
const postActionIconSize = 18.0;
const postTextStyle = TextStyle(fontSize: 15, height: 1.5);
const largePostTextSize = 18.0;

/// The line between two posts.
class TweetSeparator extends StatelessWidget {
  const TweetSeparator({super.key});

  @override
  Widget build(BuildContext context) => const Divider(height: 1, thickness: 1);
}
