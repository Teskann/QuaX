import 'package:extended_image/extended_image.dart';
import 'package:material_ui/material_ui.dart';

/// Gives [builder] the width it has, in pixels of the screen. An image decoded at that width costs less than in full
/// size, which matters as the app forgets its images each time the user leaves it.
class PixelWidthBuilder extends StatelessWidget {
  final Widget Function(int width) builder;

  const PixelWidthBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => builder((constraints.maxWidth * MediaQuery.devicePixelRatioOf(context)).ceil()),
  );
}

/// A picture decoded at the width it is shown at.
class SizedImage extends StatelessWidget {
  final String url;

  const SizedImage(this.url, {super.key});

  @override
  Widget build(BuildContext context) => PixelWidthBuilder(
    builder: (width) => ExtendedImage.network(url, fit: BoxFit.cover, cacheWidth: width, enableLoadState: false),
  );
}
