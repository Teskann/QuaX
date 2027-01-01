import 'package:quax/saved/stored_post.dart';

enum SavedSort {
  dateSaved('saved'),
  datePosted('posted');

  const SavedSort(this.prefValue);

  final String prefValue;

  static SavedSort fromPrefValue(String? prefValue) =>
      values.firstWhere((sort) => sort.prefValue == prefValue, orElse: () => dateSaved);
}

/// The order the saved posts show in.
class SavedOrder {
  final SavedSort sort;
  final bool oldestFirst;

  const SavedOrder({this.sort = SavedSort.dateSaved, this.oldestFirst = false});

  /// Reads a [prefValue] back.
  factory SavedOrder.parse(String? prefValue) {
    final parts = (prefValue ?? '').split('.');
    return SavedOrder(sort: SavedSort.fromPrefValue(parts.first), oldestFirst: parts.last == _oldestFirst);
  }

  static const _oldestFirst = 'oldest_first';
  static const _newestFirst = 'newest_first';

  String get prefValue => '${sort.prefValue}.${oldestFirst ? _oldestFirst : _newestFirst}';

  SavedOrder copyWith({SavedSort? sort, bool? oldestFirst}) =>
      SavedOrder(sort: sort ?? this.sort, oldestFirst: oldestFirst ?? this.oldestFirst);

  /// [posts] come from the last saved to the first.
  List<T> apply<T extends StoredPost>(List<T> posts) {
    final newestFirst = switch (sort) {
      SavedSort.dateSaved => posts,
      SavedSort.datePosted => [...posts]..sort((a, b) => _numericId(b).compareTo(_numericId(a))),
    };
    return oldestFirst ? newestFirst.reversed.toList() : newestFirst;
  }

  @override
  bool operator ==(Object other) => other is SavedOrder && other.sort == sort && other.oldestFirst == oldestFirst;

  @override
  int get hashCode => Object.hash(sort, oldestFirst);
}

/// The newer a post, the higher its id.
int _numericId(StoredPost post) => int.tryParse(post.id) ?? 0;
