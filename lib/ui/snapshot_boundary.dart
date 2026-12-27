import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Lets [child] be pictured as it was last drawn, even while it is being replaced.
class SnapshotBoundary extends SingleChildRenderObjectWidget {
  const SnapshotBoundary({super.key, super.child});

  @override
  RenderSnapshotBoundary createRenderObject(BuildContext context) => RenderSnapshotBoundary(
    background: Theme.of(context).colorScheme.surface,
    pixelRatio: MediaQuery.devicePixelRatioOf(context),
  );

  @override
  void updateRenderObject(BuildContext context, RenderSnapshotBoundary renderObject) => renderObject
    ..background = Theme.of(context).colorScheme.surface
    ..pixelRatio = MediaQuery.devicePixelRatioOf(context);
}

class RenderSnapshotBoundary extends RenderRepaintBoundary {
  Color background;
  double pixelRatio;
  Size? _drawnSize;

  RenderSnapshotBoundary({required this.background, required this.pixelRatio});

  @override
  void paint(PaintingContext context, Offset offset) {
    _drawnSize = size;
    super.paint(context, offset);
  }

  /// The last drawing, or null if it was never on the screen.
  ui.Image? picture() {
    final drawn = _drawnSize;
    final drawing = layer as OffsetLayer?;
    if (drawn == null || drawn.isEmpty || drawing == null) return null;

    final content = drawing.toImageSync(Offset.zero & drawn, pixelRatio: pixelRatio);
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawColor(background, BlendMode.src)
      ..drawImage(content, Offset.zero, Paint());
    final picture = recorder.endRecording();
    final image = picture.toImageSync(content.width, content.height);
    picture.dispose();
    content.dispose();
    return image;
  }
}
