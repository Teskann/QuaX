import 'package:flutter_test/flutter_test.dart';
import 'package:quax/group/feed_refresh_controller.dart';
import 'package:quax/group/feed_scroll_controller.dart';

class _List {
  var calls = 0;

  Future<bool> scrollToTop() async => ++calls > 0;

  Future<void> refresh() async => calls++;
}

void main() {
  test('Should no longer call a list that left the screen', () async {
    final list = _List();
    final scrollController = FeedScrollController()..register(list.scrollToTop);
    final refreshController = FeedRefreshController()..register(list.refresh);

    scrollController.unregister(list.scrollToTop);
    refreshController.unregister(list.refresh);
    await scrollController.scrollToTop(animate: false);
    await refreshController.refresh();

    expect(list.calls, 0, reason: 'The state of the list is disposed, so using it throws');
  });
}
