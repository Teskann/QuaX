import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/profile/media_grid/media_grid.dart';
import 'package:quax/profile/media_grid/media_grid_items/media_grid_item.dart';
import 'package:quax/user.dart';
import 'package:quax/utils/paging.dart';

enum MediaKind { photos, videos }

/// The photos of [user], or their videos.
class ProfileMediaGrid extends StatefulWidget {
  final UserWithExtra user;
  final MediaKind kind;

  const ProfileMediaGrid({super.key, required this.user, required this.kind});

  @override
  State<ProfileMediaGrid> createState() => _ProfileMediaGridState();
}

class _ProfileMediaGridState extends State<ProfileMediaGrid> {
  static const int pageSize = 20;

  late final _paging = CursorPagingController<String, MediaGridItem>(_fetchPage);
  int _loadTweetsCounter = 0;

  bool get _photos => widget.kind == MediaKind.photos;

  @override
  void dispose() {
    _paging.dispose();
    super.dispose();
  }

  Future<CursorPage<String, MediaGridItem>> _fetchPage(String? cursor) async {
    final result = await Twitter.getTweets(
      widget.user.idStr!,
      _photos ? 'photos' : 'media',
      const [],
      cursor: cursor,
      count: pageSize,
      includeReplies: false,
      getTweetsCounter: () => _loadTweetsCounter,
      incrementTweetsCounter: () => ++_loadTweetsCounter,
    );

    final page = mediaPageFromStatus(result, cursor);
    final items = page.items.where((item) => (item is PhotoGridItem) == _photos).toList();
    return (items: items, nextCursor: page.nextCursor);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return MediaGrid(
      controller: _paging.pagingController,
      firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
      newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
      errorScreenName: widget.user.screenName,
      emptyMessage: _photos ? l10n.no_photos : l10n.no_videos,
    );
  }
}
