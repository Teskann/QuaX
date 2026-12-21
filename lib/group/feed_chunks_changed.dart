import 'dart:async';

/// Tells that the chunks of the feeds may have changed, once groups, subscriptions, members or filters were saved.
class FeedChunksChanged {
  static final _changes = StreamController<void>.broadcast();
  static bool _pending = false;

  static Stream<void> get changes => _changes.stream;

  /// Emits once for all the calls made in the same moment.
  static void emit() {
    if (_pending) return;
    _pending = true;
    scheduleMicrotask(() {
      _pending = false;
      _changes.add(null);
    });
  }
}
