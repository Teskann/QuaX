import 'package:flutter_test/flutter_test.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/group_model.dart';

import '../subscriptions/fixtures.dart';
import 'open_feed.dart';

GroupsModel _groupsWith({required bool replies, required bool retweets}) => GroupsModel(
  PrefServiceCache(defaults: {optionNewGroupsIncludeReplies: replies, optionNewGroupsIncludeRetweets: retweets}),
);

Future<(bool, bool)> _filtersOf(String groupId) async {
  final group = await readSubscriptionGroup(await Repository.readOnly(), groupId);
  return (group.includeReplies, group.includeRetweets);
}

void main() {
  useFreshDatabase();

  for (final (replies, retweets) in [(true, true), (true, false), (false, true), (false, false)]) {
    test('Should create a group with replies: $replies and reposts: $retweets, as set', () async {
      final groups = _groupsWith(replies: replies, retweets: retweets);

      await groups.saveGroup(GroupDraft.empty, 'Tech');

      expect(
        await _filtersOf(groups.state.single.id),
        (replies, retweets),
        reason: 'A new group should start with the filters of the settings',
      );
    });
  }

  test('Should create a group that includes everything when nothing was set', () async {
    final groups = GroupsModel(PrefServiceCache());

    await groups.saveGroup(GroupDraft.empty, 'Tech');

    expect(await _filtersOf(groups.state.single.id), (true, true), reason: 'The default should stay as it was');
  });

  test('Should keep the filters of a group when it is edited', () async {
    final id = await createGroup('Tech', const []);
    final groups = _groupsWith(replies: false, retweets: false);

    await groups.saveGroup(await groups.loadGroupDraft(id), 'Science');

    expect(await _filtersOf(id), (true, true), reason: 'Only new groups should take the filters of the settings');
  });

  test('Should apply the filters to every group but the main feed', () async {
    final ids = [await createGroup('Tech', const []), await createGroup('News', const [])];

    await _groupsWith(replies: false, retweets: true).applyNewGroupFiltersToAllGroups();

    for (final id in ids) {
      expect(await _filtersOf(id), (false, true), reason: 'Every existing group should take the filters');
    }
    expect(await _filtersOf('-1'), (true, true), reason: 'The main feed has its own filters');
  });

  test('Should tell the open feeds that their filters changed', () async {
    await createGroup('Tech', const []);
    final groups = _groupsWith(replies: false, retweets: false);
    var reloads = 0;
    groups.addReloadListener('feed', () => reloads++);

    await groups.applyNewGroupFiltersToAllGroups();

    expect(reloads, 1, reason: 'A feed on screen should read its new filters');
  });
}
