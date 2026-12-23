import 'package:flutter_test/flutter_test.dart';
import 'package:quax/group/group_model.dart';

import 'open_feed.dart';

void main() {
  useFreshDatabase();

  test('Should show the loading of a group only before it was first read', () async {
    final model = GroupModel('-1');
    final loading = <bool>[];
    model.observer(onLoading: loading.add);
    await model.loadGroup();
    loading.clear();

    await model.loadGroup();

    expect(
      loading,
      isNot(contains(true)),
      reason: 'Reading the group again, after its subscriptions changed, keeps its feed on screen',
    );
  });

  test('F42 Should save a filter without showing the loading of the group', () async {
    final model = GroupModel('-1');
    await model.loadGroup();
    final loading = <bool>[];
    model.observer(onLoading: loading.add);

    await model.toggleSubscriptionGroupIncludeReplies(false);

    expect(loading, isNot(contains(true)), reason: 'The feed and its position stay while the filter is saved');
    expect(model.state.includeReplies, isFalse, reason: 'The filter is saved');
  });
}
