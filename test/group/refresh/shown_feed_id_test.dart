import 'package:flutter_test/flutter_test.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';

void main() {
  group('F22 the shown feed', () {
    test('Should be Following when the home tab shows it', () {
      final shown = ShownFeedId()..showHomePage('feed');

      expect(shown.id, followingFeedId, reason: 'The main feed shows Following by default');
    });

    test('Should be no feed when the home tab shows For you', () {
      final shown = ShownFeedId()
        ..showHomePage('feed')
        ..showInMainFeed(following: false);

      expect(shown.id, isNull, reason: 'For you is not a feed the refresh loads');
    });

    test('Should be no feed from the start when the home tab opens on For you', () {
      final shown = ShownFeedId(mainFeedShowsFollowing: false)..showHomePage('feed');

      expect(shown.id, isNull, reason: 'Following is not on screen, so it sends no search');
    });

    test('Should be Following again when the home tab, left on Following, shows again', () {
      final shown = ShownFeedId()
        ..showHomePage('feed')
        ..showHomePage('saved')
        ..showHomePage('feed');

      expect(shown.id, followingFeedId, reason: 'Coming back to the home tab shows its feed again');
    });

    test('Should be the group of a group tab', () {
      final shown = ShownFeedId()..showHomePage('group-42');

      expect(shown.id, '42', reason: 'A group tab shows the feed of its group');
    });

    test('Should be no feed on a tab that is not a feed', () {
      final shown = ShownFeedId()
        ..showHomePage('feed')
        ..showHomePage('trending');

      expect(shown.id, isNull, reason: 'The search tab (trending) shows no feed');
    });

    test('Should be a group opened over the tabs until it closes', () {
      final shown = ShownFeedId()..showHomePage('feed');
      final opened = shown.openGroup('7');

      expect(shown.id, '7', reason: 'The group opened over the tabs is on screen');

      shown.closeGroup(opened);

      expect(shown.id, followingFeedId, reason: 'Closing the group shows the tab under it again');
    });

    test('Should keep a group opened while another one was still closing', () {
      final shown = ShownFeedId()..showHomePage('feed');
      final closing = shown.openGroup('7');
      shown.openGroup('8');

      shown.closeGroup(closing);

      expect(shown.id, '8', reason: 'The group that closed last must not hide the one opened after it');
    });

    test('Should let a tab change under an opened group without showing it', () {
      final shown = ShownFeedId()..showHomePage('feed');
      final opened = shown.openGroup('7');

      shown.showHomePage('group-42');

      expect(shown.id, '7', reason: 'The group opened over the tabs stays on screen');

      shown.closeGroup(opened);

      expect(shown.id, '42', reason: 'The tab chosen under the group shows once it closes');
    });
  });
}
