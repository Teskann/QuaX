import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/saved/saved_tab_order.dart';

void main() {
  SavedTweetFolder folder(String id) => SavedTweetFolder(id: id, name: id, position: 0, createdAt: DateTime(2026));

  group('foldersInTabOrder()', () {
    final folders = [folder('cats'), folder('dogs'), folder('birds')];

    test('Should list the folders in the order the user gave their tabs', () {
      final stored = jsonEncode([savedTabAll, 'birds', savedTabUnfiled, 'cats', 'dogs', savedTabFavorites]);

      expect(foldersInTabOrder(folders, stored).map((f) => f.id), ['birds', 'cats', 'dogs'],
          reason: 'The "Save to folder" sheet should list the folders as they are ordered in Manage folders, '
              'without the tabs that are not folders');
    });

    test('Should keep the folders created after the order was set', () {
      final stored = jsonEncode(['dogs', 'cats']);

      expect(foldersInTabOrder(folders, stored).map((f) => f.id), ['dogs', 'cats', 'birds'],
          reason: 'A folder missing from the stored order should still be listed, after the ordered ones');
    });

    test('Should keep the order of creation when no order was set', () {
      expect(foldersInTabOrder(folders, null).map((f) => f.id), ['cats', 'dogs', 'birds'],
          reason: 'Without a custom order, the folders should keep the order they were listed in');
    });
  });

  group('visibleSavedTabs()', () {
    final folders = [folder('cats'), folder('dogs')];

    List<String> tabs(List<SavedTweetFolder> folders, [Map<String, dynamic> prefs = const {}]) =>
        visibleSavedTabs(folders, PrefServiceCache(defaults: prefs));

    test('Should start with "All" when no order was set', () {
      expect(tabs(folders), [savedTabAll, 'cats', 'dogs', savedTabUnfiled, savedTabFavorites],
          reason: 'The Saved tab should keep opening on "All" until the user moves another tab before it');
    });

    test('Should start with the tab the user put first', () {
      final order = jsonEncode(['dogs', savedTabAll]);

      expect(tabs(folders, {optionSavedTabOrder: order}).first, 'dogs',
          reason: 'The Saved tab opens on its first tab, which the user picks in Manage folders');
    });

    test('Should leave the hidden tabs out', () {
      final hidden = {
        optionSavedShowAllTab: false,
        optionSavedShowUnfiledTab: false,
        optionSavedShowFavoritesTab: false,
      };

      expect(tabs(folders, hidden), ['cats', 'dogs'], reason: 'The Saved tab must not open on a tab that is hidden');
    });

    test('Should leave "Unfiled" out without folders', () {
      expect(tabs([]), [savedTabAll, savedTabFavorites], reason: 'Without folders, "Unfiled" is the same as "All"');
    });

    test('Should keep "Unfiled" without folders when "All" is hidden', () {
      expect(tabs([], {optionSavedShowAllTab: false}), [savedTabUnfiled, savedTabFavorites],
          reason: 'The saved posts would otherwise be out of reach');
    });

    test('Should keep "Unfiled" hidden without folders when the user hid it', () {
      expect(tabs([], {optionSavedShowAllTab: false, optionSavedShowUnfiledTab: false}), [savedTabFavorites],
          reason: 'What the user hid in Manage folders should stay hidden');
    });
  });
}
