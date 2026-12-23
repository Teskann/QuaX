import 'package:material_ui/material_ui.dart';

/// Scrolls a feed back to its top, letting the list on screen do it its own way first.
class FeedScrollController extends ScrollController {
  Future<bool> Function()? _scrollListToTop;

  /// Sets how the list on screen scrolls to its top: [scrollListToTop] tells whether it did, or leaves it to this.
  void register(Future<bool> Function() scrollListToTop) {
    _scrollListToTop = scrollListToTop;
  }

  void unregister(Future<bool> Function() scrollListToTop) {
    if (identical(_scrollListToTop, scrollListToTop)) {
      _scrollListToTop = null;
    }
  }

  Future<void> scrollToTop({required bool animate}) async {
    if (await _scrollListToTop?.call() ?? false) return;
    if (!hasClients) return;
    if (!animate) {
      jumpTo(0);
      return;
    }
    await animateTo(0, duration: const Duration(seconds: 1), curve: Curves.easeInOut);
  }
}
