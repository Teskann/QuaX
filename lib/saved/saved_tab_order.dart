import 'dart:convert';

import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';

/// Tokens for the built-in tabs. Folder tabs use their folder id as the token.
const savedTabAll = 'all';
const savedTabUnfiled = 'unfiled';
const savedTabFavorites = 'favorites';

/// Resolves the ordered list of Saved tab tokens ([savedTabAll], [savedTabUnfiled]
/// and folder ids), honouring a stored custom order.
///
/// Tokens no longer valid (deleted folders) are dropped, and any token missing from
/// the stored order (newly created folders, or the built-ins) is appended in its
/// default position.
List<String> orderedSavedTabs(List<SavedTweetFolder> folders, String? storedOrder) {
  var defaults = [savedTabAll, ...folders.map((f) => f.id), savedTabUnfiled, savedTabFavorites];
  var valid = {savedTabAll, savedTabUnfiled, savedTabFavorites, ...folders.map((f) => f.id)};

  List<String> stored;
  try {
    stored = storedOrder == null || storedOrder.isEmpty
        ? <String>[]
        : (jsonDecode(storedOrder) as List).cast<String>();
  } catch (_) {
    stored = <String>[];
  }

  var order = stored.where(valid.contains).toList();
  for (var token in defaults) {
    if (!order.contains(token)) {
      order.add(token);
    }
  }

  return order;
}

/// The tabs the Saved screen shows, in order. It opens on the first one.
List<String> visibleSavedTabs(List<SavedTweetFolder> folders, BasePrefService prefs) {
  bool isShown(String option) => prefs.get<bool>(option) ?? true;

  return orderedSavedTabs(folders, prefs.get<String>(optionSavedTabOrder))
      .where((tab) => switch (tab) {
            savedTabAll => isShown(optionSavedShowAllTab),
            // Without folders, it shows the same posts as "All"
            savedTabUnfiled =>
              isShown(optionSavedShowUnfiledTab) && (folders.isNotEmpty || !isShown(optionSavedShowAllTab)),
            savedTabFavorites => isShown(optionSavedShowFavoritesTab),
            _ => true,
          })
      .toList();
}

/// The [folders] in the order of their tabs on the Saved screen.
List<SavedTweetFolder> foldersInTabOrder(List<SavedTweetFolder> folders, String? storedOrder) {
  final byId = {for (final folder in folders) folder.id: folder};
  return orderedSavedTabs(folders, storedOrder).map((token) => byId[token]).nonNulls.toList();
}
