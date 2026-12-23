import 'package:extended_image/extended_image.dart';
import 'package:flutter/widgets.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// Shows a skeleton instead of a spinner in every image that loads, except in a photo opened full screen.
void useSkeletonsForImages() {
  final fallback = ExtendedImage.globalStateWidgetBuilder;
  ExtendedImage.globalStateWidgetBuilder = (context, state) =>
      state.extendedImageLoadState == LoadState.loading && !state.imageWidget.enableSlideOutPage
      ? const LoadingSkeleton(
          // The images of an article only know their height once loaded
          child: LimitedBox(maxHeight: 200, child: Bone(width: double.infinity, height: double.infinity)),
        )
      : fallback(context, state);
}
