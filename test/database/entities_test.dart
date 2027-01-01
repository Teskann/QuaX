import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/group_model.dart' show defaultGroupIcon;

void main() {
  final tweet = SavedTweet(
      id: '1',
      user: 'dogs',
      content: '{}',
      folderIds: {'reading', 'dogs'},
      savedAt: DateTime.utc(2026, 9, 4, 13, 37, 5));

  group('SavedTweet.fromMap()', () {
    test('Should keep every field written by toMap', () {
      final restored = SavedTweet.fromMap(tweet.toMap());

      expect(restored.id, tweet.id,
          reason: 'The id is the primary key, so it should survive. Losing it makes the row '
              'impossible to find again');
      expect(restored.user, tweet.user,
          reason: 'The column is called user_id while the field is called user, so a rename on '
              'one side only would silently drop the author. Both sides should stay in step');
      expect(restored.content, tweet.content,
          reason: 'The content holds the whole saved tweet as JSON and is what the offline screen '
              'shows, so it should come back byte for byte');
      expect(restored.folderIds, tweet.folderIds,
          reason: 'The saved tweets screen groups by folder, so every folder should survive');
      expect(restored.savedAt, tweet.savedAt,
          reason: 'Saved posts are listed by the date they were saved, so a backup should keep it. Without it every '
              'post of a restored backup gets the date of the import');
    });

    for (final (folderId, folderIds) in [('reading', {'reading'}), (null, <String>{})]) {
      test('Should read the folder "$folderId" of a backup made when a post had a single one', () {
        final restored = SavedTweet.fromMap({'id': '1', 'user_id': 'dogs', 'content': '{}', 'folder_id': folderId});

        expect(restored.folderIds, folderIds, reason: 'An old backup should restore the posts where they were');
      });
    }
  });

  group('SavedTweet.copyWith()', () {
    test('Should keep the folders when they are not passed', () {
      expect(tweet.copyWith(content: 'new').folderIds, {'reading', 'dogs'},
          reason: 'Changing another field should leave the folders alone, not move the tweet out of them');
    });

    test('Should remove the folders when an empty set is passed', () {
      expect(tweet.copyWith(folderIds: {}).folderIds, isEmpty,
          reason: 'An empty set means "unfiled", not "do not change"');
    });
  });

  group('SubscriptionGroup.fromMap()', () {
    Map<String, Object?> group(Object? icon) => {
          'id': 'g1',
          'name': 'Dogs',
          'icon': icon,
          'color': null,
          'created_at': '2026-09-04T12:00:00.000',
        };

    test('Should use the default icon for the old values saved before v2.15.0', () {
      for (final old in [null, 'rss', '']) {
        expect(SubscriptionGroup.fromMap(group(old)).icon, defaultGroupIcon,
            reason: 'Groups coming from a backup older than v2.15.0 have "$old" as their icon, '
                'which the icon pack cannot read, so it should be replaced by the default');
      }
    });

    test('Should keep a real saved icon', () {
      const icon = '{"pack":"material","key":"pets"}';
      expect(SubscriptionGroup.fromMap(group(icon)).icon, icon,
          reason: 'The check for old values should only replace those, and leave every other icon '
              'untouched');
    });

    test('Should keep the colour through its ARGB number', () {
      final restored = SubscriptionGroup.fromMap({
        ...group(defaultGroupIcon),
        'color': const Color(0xFF112233).toARGB32(),
      });

      expect(restored.color?.toARGB32(), 0xFF112233,
          reason: 'The group colour is stored as a number, so it should come back the same, '
              'including the alpha part');
    });
  });

  Map<String, Object?> row({Object? verified, Object? inFeed, Object? createdAt}) => {
        'id': '1',
        'screen_name': 'dogs',
        'name': 'Dogs',
        'profile_image_url_https': null,
        'verified': verified,
        'created_at': createdAt,
        'in_feed': inFeed,
      };

  group('UserSubscription.fromMap()', () {
    test('Should read SQLite numbers as true and false', () {
      final on = UserSubscription.fromMap(row(verified: 1, inFeed: 1, createdAt: '2026-09-04'));
      final off = UserSubscription.fromMap(row(verified: 0, inFeed: 0, createdAt: '2026-09-04'));

      expect(on.verified, isTrue, reason: 'The number 1 should be read as true');
      expect(on.inFeed, isTrue,
          reason: 'The number 1 should mean the account is shown in the home feed');
      expect(off.verified, isFalse,
          reason: 'The number 0 should be read as false, so the blue check stays hidden');
      expect(off.inFeed, isFalse,
          reason: 'The in_feed column says whether the account shows in the home feed, so 0 '
              'should be read as false. Reading it as true would bring back accounts the user '
              'hid');
    });

    test('Should show in the main feed an account of a backup made before this could be chosen', () {
      final subscription = UserSubscription.fromMap(row(verified: 1, inFeed: null, createdAt: '2026-09-04'));

      expect(subscription.inFeed, isTrue,
          reason: 'Every account was in the main feed then, so the import should not empty it');
    });

    test('Should use the current time when the row has no creation date', () {
      final subscription = UserSubscription.fromMap(row(verified: 1, inFeed: 1, createdAt: null));

      expect(subscription.createdAt.difference(DateTime.now()).abs(),
          lessThan(const Duration(seconds: 5)),
          reason: 'Rows saved before the created_at column existed still have to be sorted, so a '
              'missing date should count as just added');
    });
  });

  group('UserSubscription.toMap()', () {
    test('Should write an afternoon time that fromMap can read back', () {
      final afternoon = DateTime(2026, 9, 4, 13, 37, 5);
      final subscription = UserSubscription(
          id: '1',
          screenName: 'dogs',
          name: 'Dogs',
          profileImageUrlHttps: null,
          verified: false,
          createdAt: afternoon,
          inFeed: true);

      expect(UserSubscription.fromMap(subscription.toMap()).createdAt, afternoon,
          reason: 'created_at is what orders the subscription list, so a time written by toMap '
              'should read back unchanged through fromMap. An afternoon time is used because a '
              'morning one would still pass on a format that loses the hour');
    });
  });
}
